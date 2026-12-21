import SwiftUI
import UIKit

/// Monitor externo: em vez de espelhar o iPad com bordas pretas, o app abre uma tela própria
/// em tela cheia no monitor, mostrando a transcrição grande e sincronizada.
/// O iPad continua sendo onde se digita; o monitor acompanha em tempo real.
@MainActor @Observable
final class ExternalDisplay {
    static let shared = ExternalDisplay()
    var editor: Editor?

    @ObservationIgnored private var windows: [String: UIWindow] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var registration: AnyObject?

    /// O monitor pode chegar por três caminhos: o delegate de cena (iPadOS 26), o acessório de cena
    /// (iPadOS 27) ou, quando o app roda dentro de outro (LiveContainer), só pela notificação do sistema.
    func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [UIScene.willConnectNotification, UIScene.didActivateNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ExternalDisplay.shared.attachAll() }
            })
        }
        observers.append(center.addObserver(forName: UIScene.didDisconnectNotification, object: nil, queue: .main) { note in
            let id = (note.object as? UIScene)?.session.persistentIdentifier
            MainActor.assumeIsolated { if let id { ExternalDisplay.shared.detach(id) } }
        })
        attachAll()
    }

    func attachAll() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { attach(scene) }
    }

    func attach(_ scene: UIWindowScene) {
        let id = scene.session.persistentIdentifier
        guard scene.session.role == .windowExternalDisplayNonInteractive, windows[id] == nil else { return }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: ExternalRoot())
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        windows[id] = window
        NSLog("MONITOR ligado %@", NSCoder.string(for: window.bounds))
    }

    func detach(_ id: String) {
        windows[id]?.isHidden = true
        windows[id] = nil
    }

    /// Desde o iPadOS 27 o sistema só entrega o monitor a quem registra um "scene accessory".
    /// A chamada é feita em tempo de execução para o app continuar compilando com o SDK 26.
    func register(on controller: UIViewController) {
        #if !targetEnvironment(macCatalyst)
        guard registration == nil else { return }
        let make = NSSelectorFromString("externalNonInteractiveSceneAccessoryWithConfiguration:")
        let add = NSSelectorFromString("registerSceneAccessory:")
        guard let accessoryClass = NSClassFromString("UISceneAccessory") as? NSObject.Type,
              accessoryClass.responds(to: make), controller.responds(to: add) else { return }
        let config = UISceneConfiguration(name: "monitor", sessionRole: .windowExternalDisplayNonInteractive)
        config.delegateClass = ExternalSceneDelegate.self
        guard let accessory = accessoryClass.perform(make, with: config)?.takeUnretainedValue() else { return }
        registration = controller.perform(add, with: accessory)?.takeUnretainedValue()
        NSLog("MONITOR acessorio registrado")
        #endif
    }
}

/// Fica invisível na tela principal só para registrar o monitor no controlador raiz.
struct ExternalDisplayHook: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            ExternalDisplay.shared.start()
            ExternalDisplay.shared.register(on: view.window?.rootViewController ?? self)
        }
    }
    func makeUIViewController(context: Context) -> Controller {
        let c = Controller()
        c.view.isUserInteractionEnabled = false
        c.view.backgroundColor = .clear
        return c
    }
    func updateUIViewController(_ controller: Controller, context: Context) {}
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowExternalDisplayNonInteractive {
            config.delegateClass = ExternalSceneDelegate.self
        }
        return config
    }
}

final class ExternalSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        ExternalDisplay.shared.attach(scene)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        ExternalDisplay.shared.detach(scene.session.persistentIdentifier)
    }
}

struct ExternalRoot: View {
    @AppStorage(Setting.dimInactive) private var dimInactive = true
    @AppStorage(Setting.wordHighlight) private var wordHighlight = true
    @AppStorage(Setting.showSpeaker) private var showSpeaker = true

    var body: some View {
        Group {
            if let editor = ExternalDisplay.shared.editor {
                ExternalEditor(editor: editor, dimInactive: dimInactive,
                               wordHighlight: wordHighlight, showSpeaker: showSpeaker)
            } else {
                Image(systemName: "waveform")
                    .font(.system(size: 64))
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AppBackground().ignoresSafeArea())
        .modifier(AppEnvironment())
    }
}

struct ExternalEditor: View {
    let editor: Editor
    let dimInactive: Bool
    let wordHighlight: Bool
    let showSpeaker: Bool

    /// Segue o trecho em edição; sem edição, segue o áudio.
    private var target: UUID? { editor.focusedID ?? editor.activeID }

    var body: some View {
        GeometryReader { geo in
            let scale = min(max(geo.size.width / 1180, 1), 2)
            HStack(spacing: 0) {
                if editor.project.kind == .video {
                    VideoSurface(player: editor.player.av)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 24 * scale, style: .continuous))
                        .padding(28 * scale)
                        .frame(width: geo.size.width * 0.48)
                        .frame(maxHeight: .infinity)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6 * scale) {
                            ForEach(editor.project.segments) { segment in
                                ExternalRow(
                                    segment: segment,
                                    isActive: segment.id == editor.activeID,
                                    isEditing: segment.id == editor.focusedID,
                                    speaker: showSpeaker ? editor.project.speakerName(segment.speaker) : nil,
                                    dimInactive: dimInactive,
                                    wordHighlight: wordHighlight,
                                    player: editor.player,
                                    scale: scale
                                )
                                .id(segment.id)
                            }
                        }
                        .frame(maxWidth: Metrics.column * scale)
                        .padding(.horizontal, 40 * scale)
                        .padding(.vertical, geo.size.height * 0.4)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear { if let target { proxy.scrollTo(target, anchor: .center) } }
                    .onChange(of: target) { _, id in
                        guard let id else { return }
                        withAnimation(.snappy(duration: 0.35)) { proxy.scrollTo(id, anchor: .center) }
                    }
                }
            }
        }
    }
}

private struct ExternalRow: View {
    let segment: Segment
    let isActive: Bool
    let isEditing: Bool
    let speaker: String?
    let dimInactive: Bool
    let wordHighlight: Bool
    let player: Player
    let scale: CGFloat
    @Environment(\.colors) private var colors

    private var lit: Bool { !dimInactive || isActive || isEditing }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20 * scale) {
            Text(timecode(segment.start))
                .font(.system(size: 14 * scale, weight: .medium).monospacedDigit())
                .foregroundStyle(lit ? Theme.secondary : Theme.faded)
                .frame(width: 90 * scale, alignment: .leading)

            VStack(alignment: .leading, spacing: 4 * scale) {
                if let speaker {
                    Text(speaker)
                        .font(.system(size: 13 * scale, weight: .semibold))
                        .foregroundStyle(lit ? Theme.secondary : Theme.faded)
                }
                Group {
                    if isActive && wordHighlight && !isEditing {
                        SpokenText(segment: segment, player: player)
                    } else {
                        Text(segment.text.isEmpty ? " " : segment.text)
                    }
                }
                .font(.system(size: 22 * scale))
                .lineSpacing(5 * scale)
                .foregroundStyle(lit ? Theme.text : Theme.faded)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(colors.bar)
                        .frame(width: 3 * scale)
                        .offset(x: -14 * scale)
                        .opacity(isEditing ? 1 : 0)
                }
            }
        }
        .padding(.vertical, 8 * scale)
        .animation(.easeOut(duration: 0.18), value: lit)
    }
}
