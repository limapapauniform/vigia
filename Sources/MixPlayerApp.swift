import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct MixPlayerApp: App {
    @StateObject private var model = PlayerModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .onOpenURL { model.open($0) }
        }
    }
}

@MainActor
final class PlayerModel: ObservableObject {
    let player = AVPlayer()

    @Published var title: String?
    @Published var errorMessage: String?
    @Published var volume: Float = 1 {
        didSet { player.volume = volume }
    }

    private var currentURL: URL?

    /// `.mixWithOthers` impede que este app pause o Apple Music.
    private func activateMixing() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
    }

    func open(_ url: URL) {
        do {
            try activateMixing()
        } catch {
            errorMessage = "Não foi possível ativar a mistura de áudio: \(error.localizedDescription)"
            return
        }

        // Os arquivos recebidos são cópias; apaga a anterior para liberar espaço.
        let previous = currentURL
        currentURL = url
        title = url.lastPathComponent
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.volume = volume
        player.play()

        if let previous, previous != url {
            try? FileManager.default.removeItem(at: previous)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: PlayerModel
    @State private var showingPicker = false

    var body: some View {
        VStack(spacing: 0) {
            if model.title == nil {
                emptyState
            } else {
                PlayerView(player: model.player)
                controls
            }
        }
        .sheet(isPresented: $showingPicker) {
            VideoPicker { model.open($0) }
        }
        .alert(
            "Erro",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "play.rectangle.on.rectangle")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("Dê play no Apple Music e abra um vídeo")
                .font(.title3)
                .multilineTextAlignment(.center)
            Button("Abrir vídeo") { showingPicker = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Text(model.title ?? "")
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "speaker.wave.2.fill")
                .accessibilityHidden(true)
            Slider(value: $model.volume, in: 0...1)
                .frame(maxWidth: 220)
                .accessibilityLabel("Volume do vídeo")
            Button("Abrir outro") { showingPicker = true }
        }
        .padding()
    }
}

struct PlayerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        // Deixa os controles da tela bloqueada com o Apple Music.
        controller.updatesNowPlayingInfoCenter = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
}

/// Seletor do sistema: mostra o Google Drive quando o app dele está instalado.
struct VideoPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.movie, .audio],
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            if let url = urls.first { onPick(url) }
        }
    }
}
