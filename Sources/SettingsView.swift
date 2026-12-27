import SwiftUI
import AVFoundation

struct SettingsView: View {
    enum Page: Hashable { case account, teacher, appearance, glass, colors }
    struct Entry: Identifiable { let id = UUID(); var page: Page? }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.pureBlack) private var pureBlack
    @State private var path: [Page]

    init(entry: Entry) { _path = State(initialValue: entry.page.map { [$0] } ?? []) }

    var body: some View {
        NavigationStack(path: $path) {
            SettingsPage {
                Card {
                    link("ElevenLabs", icon: "key", .account)
                    CardDivider()
                    link("Professor", icon: "person.wave.2", .teacher)
                }
                Card {
                    link("Aparência", icon: "circle.lefthalf.filled", .appearance)
                    CardDivider()
                    link("Vidro", icon: "drop", .glass)
                    CardDivider()
                    link("Cores", icon: "paintpalette", .colors)
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .account: AccountSettings()
                case .teacher: TeacherSettings()
                case .appearance: AppearanceSettings()
                case .glass: GlassSettings()
                case .colors: ColorSettings()
                }
            }
        }
        .presentationSizing(.form)
        .presentationBackground(Theme.background(pureBlack))
    }

    private func link(_ title: String, icon: String, _ page: Page) -> some View {
        NavigationLink(value: page) {
            CardRow {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.secondary).frame(width: 24)
                Text(title)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.tertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

struct AccountSettings: View {
    @Environment(Store.self) private var store
    @State private var draft = ""
    @State private var info: Subscription?
    @State private var error: String?
    @State private var busy = false
    @Environment(\.colors) private var colors

    var body: some View {
        Group {
            if store.key.isEmpty {
                Card {
                    CardRow {
                        SecureField("Chave da API", text: $draft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit(save)
                        PasteButton(payloadType: String.self) { items in
                            if let s = items.first { Task { @MainActor in draft = s; save() } }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                }
                Button(action: save) {
                    Text("Conectar").font(.system(size: 17, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 30)
                }
                .modifier(ProminentGlass(color: colors.button, neutral: colors.buttonIsNeutral))
                .controlSize(.large)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                VStack(spacing: 0) {
                    SectionLabel("Como pegar a chave")
                    Card {
                        step("1.", "Abra a página de chaves da ElevenLabs e crie uma.")
                        CardDivider()
                        step("2.", "Libere: Text to Speech, Speech to Text, ElevenAgents (escrita), Voices (leitura) e User (leitura).")
                        CardDivider()
                        step("3.", "Copie a chave e cole aqui. Ela fica só neste aparelho.")
                        CardDivider()
                        Link(destination: URL(string: "https://elevenlabs.io/app/settings/api-keys")!) {
                            CardRow { Text("Abrir a página de chaves"); Spacer(); Image(systemName: "arrow.up.right").foregroundStyle(Theme.secondary) }
                        }
                    }
                }
            } else {
                Card {
                    SettingRow(title: "Chave") { Text("•••• " + store.key.suffix(4)).foregroundStyle(Theme.secondary) }
                    if let info {
                        CardDivider()
                        SettingRow(title: "Créditos restantes") {
                            Text("\(info.remaining.formatted()) de \(info.character_limit.formatted())")
                                .monospacedDigit().foregroundStyle(Theme.secondary)
                        }
                        if let reset = info.next_character_count_reset_unix {
                            CardDivider()
                            SettingRow(title: "Renovam em") {
                                Text(Date(timeIntervalSince1970: reset).formatted(.dateTime.day().month(.wide))).foregroundStyle(Theme.secondary)
                            }
                        }
                    } else if busy {
                        CardDivider()
                        CardRow { ProgressView(); Text("Verificando").foregroundStyle(Theme.secondary) }
                    }
                }
                Card {
                    Button(role: .destructive) { store.key = ""; info = nil; error = nil } label: {
                        CardRow { Text("Remover a chave").foregroundStyle(Marks.wrong) }
                    }
                    .buttonStyle(.plain)
                }
            }
            if let error {
                Text(error).font(.system(size: 15)).foregroundStyle(Marks.wrong)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
            }
        }
        .settingsPage("ElevenLabs")
        .task { if !store.key.isEmpty { await check() } }
    }

    private func step(_ n: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(n).foregroundStyle(Theme.secondary)
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 16)).padding(.horizontal, 18).padding(.vertical, 13)
    }

    private func save() {
        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        store.key = key
        draft = ""
        Task { await check() }
    }

    private func check() async {
        busy = true
        error = nil
        defer { busy = false }
        do { info = try await store.api.subscription() } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
}

struct TeacherSettings: View {
    @AppStorage(Setting.voiceName) private var voice = "Jessica"
    @AppStorage(Setting.level) private var level = 1
    @AppStorage(Setting.corrections) private var corrections = true
    @AppStorage(Setting.speed) private var speed = 1.0
    @AppStorage(Setting.richVoice) private var rich = false

    var body: some View {
        Group {
            Card {
                NavigationLink { VoicePicker() } label: {
                    CardRow {
                        Text("Voz")
                        Spacer()
                        Text(voice).foregroundStyle(Theme.secondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 0) {
                SectionLabel("Na conversa")
                Card {
                    CardRow {
                        Picker("Seu nível", selection: $level) {
                            Text("Iniciante").tag(0)
                            Text("Intermediário").tag(1)
                            Text("Avançado").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    CardDivider()
                    SettingToggle(title: "Mostrar correções na tela", isOn: $corrections)
                    CardDivider()
                    SettingSlider(title: "Velocidade da fala", value: $speed, range: 0.7...1.2, step: 0.05) {
                        $0.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "pt_BR"))) + "×"
                    }
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Na pronúncia")
                Card { SettingToggle(title: "Voz mais natural (gasta mais créditos)", isOn: $rich) }
            }
        }
        .settingsPage("Professor")
    }
}

struct VoicePicker: View {
    @Environment(Store.self) private var store
    @AppStorage(Setting.voiceID) private var id = ""
    @AppStorage(Setting.voiceName) private var name = ""
    @State private var voices: [Voice] = []
    @State private var error: String?
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if let error {
                Text(error).foregroundStyle(Marks.wrong).padding(.top, 40)
            } else if voices.isEmpty {
                ProgressView().padding(.top, 60)
            } else {
                Card {
                    ForEach(Array(voices.enumerated()), id: \.element.id) { i, v in
                        if i > 0 { CardDivider() }
                        Button { choose(v) } label: {
                            CardRow {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(v.shortName)
                                    if !v.detail.isEmpty { Text(v.detail).font(.system(size: 13)).foregroundStyle(Theme.secondary) }
                                }
                                .padding(.vertical, 8)
                                Spacer()
                                if v.id == id { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .settingsPage("Voz")
        .task {
            do {
                // Só vozes em inglês; as americanas primeiro.
                let all = try await store.api.voices().filter { ($0.labels?["language"] ?? "en") == "en" }
                let american = all.filter { $0.labels?["accent"]?.contains("american") == true }
                voices = american + all.filter { !american.contains($0) }
                if voices.isEmpty { error = "Nenhuma voz em inglês na sua conta." }
            } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
        .onDisappear { player?.pause() }
    }

    /// Escolher já toca uma amostra, que não gasta créditos.
    private func choose(_ v: Voice) {
        id = v.id
        name = v.shortName
        guard let s = v.preview_url, let url = URL(string: s) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = AVPlayer(url: url)
        player?.play()
    }
}

struct AppearanceSettings: View {
    @AppStorage(Setting.appearance) private var appearance = 0
    @AppStorage(Setting.pureBlack) private var pureBlack = false
    @AppStorage(Setting.fontDesign) private var font = 0
    @AppStorage(Setting.textSize) private var size = 22.0
    @AppStorage(Setting.lineSpacing) private var spacing = 5.0

    var body: some View {
        Group {
            Card {
                CardRow {
                    Picker("Tema", selection: $appearance) {
                        Text("Automático").tag(0)
                        Text("Claro").tag(1)
                        Text("Escuro").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                CardDivider()
                SettingToggle(title: "Preto puro no modo escuro", isOn: $pureBlack)
            }
            VStack(spacing: 0) {
                SectionLabel("Texto")
                Card {
                    SettingRow(title: "Fonte") {
                        Picker("Fonte", selection: $font) {
                            ForEach(FontChoice.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                        }
                        .labelsHidden()
                        .tint(Theme.secondary)
                    }
                    CardDivider()
                    SettingSlider(title: "Tamanho", value: $size, range: 15...32, step: 1) { "\(Int($0)) pt" }
                    CardDivider()
                    SettingSlider(title: "Espaço entre linhas", value: $spacing, range: 0...14, step: 1) { "\(Int($0))" }
                    CardDivider()
                    Text("Sure thing! We're actually out of oat milk right now. Would almond work for you?")
                        .font(.system(size: size, design: FontChoice(rawValue: font)?.design ?? .default))
                        .lineSpacing(spacing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                }
            }
        }
        .settingsPage("Aparência")
    }
}
