import SwiftUI

struct ConversationView: View {
    @State private var talk: Conversation
    let close: (Session?) -> Void
    @Environment(\.colors) private var colors
    @Environment(\.scenePhase) private var scenePhase

    init(scenario: Scenario, store: Store, close: @escaping (Session?) -> Void) {
        _talk = State(initialValue: Conversation(scenario: scenario, store: store))
        self.close = close
    }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppBackground().ignoresSafeArea())
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    if talk.phase == .live { bar.padding(.bottom, 8) }
                }
                .navigationTitle(talk.scenario.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { leave() }.keyboardShortcut(.cancelAction)
                    }
                }
        }
        .onAppear {
            talk.start()
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            talk.end()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: scenePhase) { _, p in if p == .background { talk.end() } }
        .onChange(of: talk.phase) { _, p in if p == .ended { leave() } }
    }

    private var hasMine: Bool { talk.session.turns.contains(where: \.mine) }

    private func leave() {
        talk.end()
        close(hasMine && !LaunchOptions.demo ? talk.session : nil)
    }

    @ViewBuilder private var content: some View {
        switch talk.phase {
        case .connecting:
            VStack(spacing: 16) {
                ProgressView()
                Text("Chamando o professor").foregroundStyle(Theme.secondary)
            }
            .font(.system(size: 17))
        case .failed(let message):
            VStack(spacing: 24) {
                Image(systemName: "exclamationmark.bubble").font(.system(size: 40)).foregroundStyle(Theme.tertiary)
                Text(message).font(.system(size: 17)).multilineTextAlignment(.center)
                Button { leave() } label: {
                    Text(hasMine ? "Ver a conversa" : "Voltar").font(.system(size: 17, weight: .semibold)).padding(.horizontal, 12)
                }
                .modifier(ProminentGlass(color: colors.button, neutral: colors.buttonIsNeutral))
                .controlSize(.large)
            }
            .padding(32)
            .frame(maxWidth: 480)
        case .live, .ended:
            ScrollViewReader { proxy in
                ScrollView {
                    TranscriptView(session: talk.session, dim: true)
                        .padding(.bottom, 24)
                    Color.clear.frame(height: 1).id("fim")
                }
                .onChange(of: talk.session.turns, initial: true) {
                    withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo("fim", anchor: .bottom) }
                }
            }
        }
    }

    /// Microfone separado e uma barra de vidro com o estado, como o play e a barra de tempo do Transcritor.
    private var bar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                Button { talk.muted.toggle() } label: {
                    Image(systemName: talk.muted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 60, height: 60)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(colors.playIsNeutral ? Theme.text : colors.play.onColor)
                .appGlass(in: .circle, color: colors.playIsNeutral ? nil : colors.play)
                .keyboardShortcut("m", modifiers: [])
                .accessibilityLabel(talk.muted ? "Ligar o microfone" : "Desligar o microfone")

                HStack(spacing: 12) {
                    LevelBars(level: talk.speaking || talk.muted ? 0 : talk.level)
                    Text(talk.muted ? "Microfone desligado" : talk.speaking ? "Professor falando" : "Sua vez")
                        .font(.system(size: 15, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let started = talk.started {
                        TimelineView(.periodic(from: started, by: 1)) { t in
                            Text(clock(t.date.timeIntervalSince(started)))
                                .font(.system(size: 13, weight: .medium).monospacedDigit())
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Button { leave() } label: {
                        Text("Encerrar").font(.system(size: 15, weight: .semibold))
                            .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Marks.wrong)
                }
                .padding(.leading, 18)
                .padding(.trailing, 14)
                .frame(height: 56)
                .appGlass(in: .capsule)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: Column.width)
    }
}

/// Barrinhas que acompanham a voz.
struct LevelBars: View {
    let level: Float
    @Environment(\.colors) private var colors
    private let shape: [CGFloat] = [0.45, 0.8, 1, 0.65, 0.4]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(shape.indices, id: \.self) { i in
                Capsule().fill(colors.bar).frame(width: 3, height: 4 + 20 * shape[i] * CGFloat(min(1, level)))
            }
        }
        .frame(height: 24)
        .animation(.easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }
}

/// O texto da conversa, com as correções logo abaixo da fala.
struct TranscriptView: View {
    let session: Session
    let dim: Bool
    @AppStorage(Setting.fontDesign) private var font = 0
    @AppStorage(Setting.textSize) private var size = 22.0
    @AppStorage(Setting.lineSpacing) private var spacing = 5.0

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 22) {
            ForEach(Array(session.turns.enumerated()), id: \.element.id) { i, turn in
                let lit = !dim || i >= session.turns.count - 2
                VStack(alignment: .leading, spacing: 5) {
                    Text(turn.mine ? "Você" : "Professor")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(lit ? Theme.secondary : Theme.faded)
                    Text(turn.text)
                        .font(.system(size: size, design: FontChoice(rawValue: font)?.design ?? .default))
                        .lineSpacing(spacing)
                        .foregroundStyle(lit ? Theme.text : Theme.faded)
                        .textSelection(.enabled)
                    ForEach(turn.corrections) { CorrectionCard(correction: $0).padding(.top, 8) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .frame(maxWidth: Column.width)
        .frame(maxWidth: .infinity)
    }
}

struct CorrectionCard: View {
    let correction: Correction
    @Environment(Store.self) private var store

    private var saved: Bool { store.phrases.contains(correction.corrected) }

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(correction.original)
                        .font(.system(size: 15)).strikethrough().foregroundStyle(Theme.secondary)
                    Text(correction.corrected)
                        .font(.system(size: 17, weight: .semibold))
                    if !correction.explanation.isEmpty {
                        Text(correction.explanation)
                            .font(.system(size: 14)).foregroundStyle(Theme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { store.add(correction.corrected) } label: {
                    Image(systemName: saved ? "checkmark" : "plus")
                        .font(.system(size: 17, weight: .medium))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(saved)
                .accessibilityLabel(saved ? "Salva nas minhas frases" : "Salvar para treinar")
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 12)
        }
    }
}

struct SessionView: View {
    let session: Session
    @Environment(\.colors) private var colors

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if !session.corrections.isEmpty {
                    NavigationLink(value: Route.practice(session.corrections.map(\.corrected).uniqued(), 0)) {
                        Label(session.corrections.count == 1 ? "Treinar a correção" : "Treinar as correções", systemImage: "waveform")
                            .labelStyle(.titleAndIcon)
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .modifier(ProminentGlass(color: colors.button, neutral: colors.buttonIsNeutral))
                    .controlSize(.large)
                    .padding(.horizontal, 22)
                    .frame(maxWidth: Column.width)
                }
                TranscriptView(session: session, dim: false)
            }
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(AppBackground().ignoresSafeArea())
        .navigationTitle(session.title)
        .navigationSubtitle(clock(session.duration))
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
