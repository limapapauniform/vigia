import SwiftUI

struct HomeView: View {
    enum Tab: Int { case talk, sounds, history }

    @Environment(Store.self) private var store
    @State private var path: [Route] = []
    @State private var tab = Tab.talk
    @State private var live: Scenario?
    @State private var settings: SettingsView.Entry?
    @State private var custom = false
    @State private var customText = ""
    @Environment(\.colors) private var colors

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                BigHeader(title: "Prosa") {
                    Button { settings = .init(page: nil) } label: { TopIcon(symbol: "gearshape", size: 21) }
                        .keyboardShortcut(",")
                        .accessibilityLabel("Ajustes")
                }
                Picker("Seção", selection: $tab) {
                    Text("Conversa").tag(Tab.talk)
                    Text("Pronúncia").tag(Tab.sounds)
                    Text("Histórico").tag(Tab.history)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                ScrollView {
                    VStack(spacing: 4) {
                        if store.key.isEmpty && !LaunchOptions.demo { connectCard }
                        switch tab {
                        case .talk: talk
                        case .sounds: sounds
                        case .history: history
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .frame(maxWidth: Column.width)
            .frame(maxWidth: .infinity)
            .background(AppBackground().ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .pack(let id):
                    if let pack = Pack.all.first(where: { $0.id == id }) { PackView(pack: pack) }
                case .phrases: MyPhrasesView()
                case .practice(let list, let i): PracticeView(phrases: list, index: i, store: store)
                case .session(let id):
                    if let s = store.sessions.first(where: { $0.id == id }) { SessionView(session: s) }
                }
            }
        }
        .fullScreenCover(item: $live) { scenario in
            ConversationView(scenario: scenario, store: store) { session in
                live = nil
                if let session { path = [.session(session.id)] }
            }
            .modifier(AppEnvironment())
        }
        .sheet(item: $settings) { SettingsView(entry: $0) }
        .sheet(isPresented: $custom) { customSheet }
        .onAppear(perform: demo)
    }

    private var connectCard: some View {
        Button { settings = .init(page: .account) } label: {
            Card {
                HStack(spacing: 14) {
                    Image(systemName: "key")
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Conectar a ElevenLabs").font(.system(size: 17, weight: .semibold))
                        Text("Cole a chave da sua conta para começar")
                            .font(.system(size: 13)).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.tertiary)
                }
                .padding(16)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    @ViewBuilder private var talk: some View {
        ForEach(Scenario.all) { s in
            Button { open(s) } label: { ListRow(icon: s.icon, title: s.title, subtitle: s.subtitle) { chevron } }
        }
        .buttonStyle(RowButton())
        Button { custom = true } label: {
            ListRow(icon: "wand.and.stars", title: "Criar situação", subtitle: "Descreva com quem e sobre o que falar") { chevron }
        }
        .buttonStyle(RowButton())
    }

    @ViewBuilder private var sounds: some View {
        NavigationLink(value: Route.phrases) {
            ListRow(icon: "text.quote", title: "Minhas frases", subtitle: "As que você escreveu ou salvou das conversas") {
                Text("\(store.phrases.count)")
                    .font(.system(size: 14, weight: .medium).monospacedDigit()).foregroundStyle(Theme.secondary)
            }
        }
        .buttonStyle(RowButton())
        ForEach(Pack.all) { p in
            NavigationLink(value: Route.pack(p.id)) {
                ListRow(icon: "waveform", title: p.title, subtitle: p.subtitle) {
                    let done = store.progress(p.phrases)
                    Percent(value: done == 0 ? nil : Int(done * 100))
                }
            }
            .buttonStyle(RowButton())
        }
    }

    @ViewBuilder private var history: some View {
        if store.sessions.isEmpty {
            EmptyNote(icon: "clock", title: "Nenhuma conversa ainda", text: "O texto e as correções de cada conversa ficam aqui.")
        }
        ForEach(store.sessions) { s in
            NavigationLink(value: Route.session(s.id)) {
                ListRow(icon: s.icon, title: s.title,
                        subtitle: s.date.formatted(.dateTime.day().month().hour().minute()) + " · " + clock(s.duration)) {
                    if !s.corrections.isEmpty {
                        Label("\(s.corrections.count)", systemImage: "pencil.line")
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.secondary)
                            .accessibilityLabel("\(s.corrections.count) correções")
                    }
                }
            }
            .buttonStyle(RowButton())
            .contextMenu { Button("Apagar", systemImage: "trash", role: .destructive) { store.delete(s) } }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.tertiary)
    }

    private var customSheet: some View {
        TextSheet(title: "Criar situação", placeholder: "Ex.: ligar para o suporte porque a internet caiu", text: $customText,
                  close: { custom = false }) {
            let s = Scenario.custom(customText.trimmingCharacters(in: .whitespacesAndNewlines))
            custom = false
            customText = ""
            // A folha precisa sair antes de a conversa entrar.
            Task { try? await Task.sleep(for: .milliseconds(450)); open(s) }
        }
    }

    private func open(_ s: Scenario) {
        if store.key.isEmpty && !LaunchOptions.demo { settings = .init(page: .account) } else { live = s }
    }

    private func demo() {
        guard path.isEmpty else { return }
        if LaunchOptions.has("-pronuncia") { tab = .sounds }
        if LaunchOptions.has("-historico") { tab = .history }
        if LaunchOptions.has("-pacote") { path = [.pack("th")] }
        if LaunchOptions.has("-treino") { path = [.practice(Pack.all[0].phrases, 0)] }
        if LaunchOptions.has("-sessao"), let s = store.sessions.first { path = [.session(s.id)] }
        if LaunchOptions.has("-conversa") { live = Scenario.all[1] }
        if LaunchOptions.has("-ajustes") { settings = .init(page: nil) }
        if LaunchOptions.has("-conta") { settings = .init(page: .account) }
        if LaunchOptions.has("-professor") { settings = .init(page: .teacher) }
        if LaunchOptions.has("-criar") { custom = true }
    }
}

/// Folha com um campo de texto grande.
struct TextSheet: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let close: () -> Void
    let confirm: () -> Void
    @FocusState private var focused: Bool
    @Environment(\.pureBlack) private var pureBlack

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            VStack {
                Card {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(4...8)
                        .font(.system(size: 17))
                        .focused($focused)
                        .padding(18)
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(Theme.background(pureBlack).ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close, action: close) }
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm, action: confirm).disabled(empty) }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background(pureBlack))
        .onAppear { focused = true }
    }
}
