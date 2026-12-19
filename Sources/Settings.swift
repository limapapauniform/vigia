import SwiftUI

/// Ajustes em categorias, como no app Ajustes: uma lista curta na entrada e cada grupo na sua página.
struct SettingsView: View {
    enum Page: String, Hashable {
        case appearance = "aparencia", glass = "vidro", colors = "cores", reading = "leitura", layout = "layout"
        case playback = "reproducao", export = "exportacao", shortcuts = "atalhos"
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.pureBlack) private var pureBlack
    @State private var path: [Page] = []

    var body: some View {
        NavigationStack(path: $path) {
            SettingsPage {
                Card {
                    link("Aparência", icon: "circle.lefthalf.filled", .appearance)
                    CardDivider()
                    link("Vidro", icon: "drop", .glass)
                    CardDivider()
                    link("Cores", icon: "paintpalette", .colors)
                    CardDivider()
                    link("Leitura", icon: "text.alignleft", .reading)
                    CardDivider()
                    link("Layout", icon: "rectangle.split.2x1", .layout)
                    CardDivider()
                    link("Reprodução", icon: "play.circle", .playback)
                    CardDivider()
                    link("Exportação", icon: "square.and.arrow.up", .export)
                }
                Card {
                    link("Atalhos de teclado", icon: "keyboard", .shortcuts)
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .appearance: AppearanceSettings()
                case .glass: GlassSettings()
                case .colors: ColorSettings()
                case .reading: ReadingSettings()
                case .layout: LayoutSettings()
                case .playback: PlaybackSettings()
                case .export: ExportSettings()
                case .shortcuts: ShortcutsList().settingsPage("Atalhos de teclado")
                }
            }
        }
        .presentationSizing(.form)
        .presentationBackground(Theme.background(pureBlack))
        .onAppear {
            if let raw = UserDefaults.standard.string(forKey: "paginaAjustes"), let page = Page(rawValue: raw) {
                path = [page]
            }
        }
    }

    private func link(_ title: String, icon: String, _ page: Page) -> some View {
        NavigationLink(value: page) {
            CardRow {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 24)
                Text(title)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Fundo, rolagem e margens iguais em todas as páginas dos ajustes.
struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.pureBlack) private var pureBlack

    var body: some View {
        ScrollView {
            VStack(spacing: 24) { content }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
        }
        .background(Theme.background(pureBlack).ignoresSafeArea())
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }
}

extension View {
    func settingsPage(_ title: String) -> some View {
        SettingsPage { self }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Linha com rótulo à esquerda e controle à direita.
struct SettingRow<Control: View>: View {
    let title: String
    @ViewBuilder var control: Control

    var body: some View {
        CardRow {
            Text(title)
            Spacer(minLength: 16)
            control
        }
    }
}

struct SettingToggle: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.colors) private var colors

    var body: some View {
        CardRow {
            Toggle(title, isOn: $isOn).tint(colors.toggle)
        }
    }
}

struct SettingSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value))
                    .font(.system(size: 15).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
            }
            Slider(value: $value, in: range, step: step)
        }
        .font(.system(size: 17))
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

// MARK: Páginas

struct AppearanceSettings: View {
    @AppStorage(Setting.appearance) private var appearance = 0
    @AppStorage(Setting.pureBlack) private var pureBlack = false
    @AppStorage(Setting.fontDesign) private var font = 0
    @AppStorage(Setting.textSize) private var size = 19.0
    @AppStorage(Setting.lineSpacing) private var spacing = 4.0
    @AppStorage(Setting.columnWidth) private var width = 1
    @Environment(\.horizontalSizeClass) private var sizeClass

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
                    SettingSlider(title: "Tamanho", value: $size, range: 14...32, step: 1) { "\(Int($0)) pt" }
                    CardDivider()
                    SettingSlider(title: "Espaço entre linhas", value: $spacing, range: 0...14, step: 1) { "\(Int($0))" }
                    if sizeClass != .compact {
                    CardDivider()
                    CardRow {
                        Text("Largura do texto")
                        Spacer(minLength: 16)
                        Picker("Largura", selection: $width) {
                            ForEach(ColumnWidth.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 270)
                    }
                    }
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Prévia")
                Card {
                    // Mesmo tamanho, fonte e espaço do editor; a largura é a fração da coluna larga.
                    Text("Aquilo não pareceu fazer sentido para mim, certamente não foi justo. A gente conversou bastante sobre isso depois da aula, mas ninguém sabia muito bem o que fazer naquele momento, e cada um foi para um lado.")
                        .font(.system(size: size, design: FontChoice(rawValue: font)?.design ?? .default))
                        .lineSpacing(spacing)
                        .foregroundStyle(Theme.text)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .containerRelativeFrame(.horizontal, alignment: .leading) { length, _ in
                            max(200, (length - 80) * (ColumnWidth(rawValue: width)?.points ?? 860) / ColumnWidth.wide.points)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 18)
                        .padding(.horizontal, 18)
                        .animation(.snappy(duration: 0.25), value: width)
                }
            }
        }
        .settingsPage("Aparência")
    }
}

struct GlassSettings: View {
    @AppStorage(Setting.glassClear) private var glassClear = false
    @AppStorage(Setting.glassDim) private var glassDim = 0.3
    @AppStorage(Setting.glassBorder) private var glassBorder = true

    var body: some View {
        Group {
            Card { GlassPreview() }
            Card {
                SettingToggle(title: "Transparente", isOn: $glassClear)
                CardDivider()
                SettingSlider(title: "Escurecer", value: $glassDim, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                CardDivider()
                SettingToggle(title: "Contorno", isOn: $glassBorder)
            }
        }
        .settingsPage("Vidro")
    }
}

/// Os botões do topo, o play e a barra de tempo sobre um texto, para ver o vidro como fica no editor.
private struct GlassPreview: View {
    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    Text(["Aquilo não pareceu fazer sentido para mim,", "certamente não foi justo. A gente conversou",
                          "bastante sobre isso depois da aula, mas", "ninguém sabia muito bem o que fazer."][i])
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(i == 1 ? Theme.text : Theme.faded)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            HStack(spacing: 10) {
                Image(systemName: "play.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 52, height: 52)
                    .appGlass(in: .circle)
                HStack(spacing: 18) {
                    Image(systemName: "gobackward.5")
                    Image(systemName: "goforward.5")
                    Capsule().fill(Theme.text).frame(width: 60, height: 4)
                        .frame(width: 150, alignment: .leading)
                        .background(Capsule().fill(Theme.tertiary).frame(height: 4))
                    Text("1×").font(.system(size: 14, weight: .semibold))
                }
                .font(.system(size: 16, weight: .medium))
                .padding(.horizontal, 18)
                .frame(height: 46)
                .appGlass(in: .capsule)
            }
            .foregroundStyle(Theme.text)
            .offset(y: 4)
        }
        .frame(height: 130)
        .clipped()
    }
}

struct ColorSettings: View {
    var body: some View {
        Card {
            row("Interruptores", key: Setting.colorToggle, fallback: "sistema")
            CardDivider()
            row("Botões de confirmar", key: Setting.colorButton, fallback: "neutro")
            CardDivider()
            row("Palavra falada", key: Setting.colorWord, fallback: "neutro")
            CardDivider()
            row("Botão de play", key: Setting.colorPlay, fallback: "neutro")
            CardDivider()
            row("Barra de tempo", key: Setting.colorBar, fallback: "neutro")
        }
        .settingsPage("Cores")
    }

    private func row(_ title: String, key: String, fallback: String) -> some View {
        ColorRow(title: title, key: key, fallback: fallback)
    }
}

private struct ColorRow: View {
    let title: String
    let key: String
    let fallback: String
    @AppStorage private var value: String

    init(title: String, key: String, fallback: String) {
        self.title = title
        self.key = key
        self.fallback = fallback
        _value = AppStorage(wrappedValue: fallback, key)
    }

    var body: some View {
        NavigationLink {
            ColorPickerPage(title: title, value: $value)
        } label: {
            CardRow {
                Text(title)
                Spacer()
                Text(ColorChoice.name(value))
                    .foregroundStyle(Theme.secondary)
                Swatch(color: ColorChoice.color(value), size: 22)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

struct Swatch: View {
    let color: Color
    var size: CGFloat = 24

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Theme.separator, lineWidth: 1))
    }
}

private struct ColorPickerPage: View {
    let title: String
    @Binding var value: String

    var body: some View {
        Group {
            Card {
                ForEach(Array(ColorChoice.presets.enumerated()), id: \.element.id) { index, preset in
                    if index > 0 { CardDivider() }
                    Button { value = preset.id } label: {
                        CardRow {
                            Swatch(color: preset.color)
                            Text(preset.name)
                            Spacer()
                            if value == preset.id {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Card {
                CardRow {
                    ColorPicker(selection: Binding(
                        get: { ColorChoice.color(value) },
                        set: { value = ColorChoice.hex(from: $0) }
                    ), supportsOpacity: false) {
                        HStack {
                            Text("Personalizada")
                            Spacer()
                            if value.hasPrefix("hex:") {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                        }
                    }
                }
            }
        }
        .settingsPage(title)
    }
}

struct ReadingSettings: View {
    @AppStorage(Setting.dimInactive) private var dim = true
    @AppStorage(Setting.wordHighlight) private var word = true
    @AppStorage(Setting.followAudio) private var follow = true
    @AppStorage(Setting.showSpeaker) private var speaker = true
    @AppStorage(Setting.showTimecodes) private var times = true
    @AppStorage(Setting.showReviewed) private var reviewed = true

    var body: some View {
        Group {
            Card {
                SettingToggle(title: "Destacar só o trecho falado", isOn: $dim)
                CardDivider()
                SettingToggle(title: "Destacar a palavra falada", isOn: $word)
                CardDivider()
                SettingToggle(title: "Acompanhar o áudio rolando o texto", isOn: $follow)
            }
            Card {
                SettingToggle(title: "Mostrar quem fala", isOn: $speaker)
                CardDivider()
                SettingToggle(title: "Mostrar os tempos", isOn: $times)
                CardDivider()
                SettingToggle(title: "Mostrar a marca de revisado", isOn: $reviewed)
            }
        }
        .settingsPage("Leitura")
    }
}

struct LayoutSettings: View {
    @AppStorage(Setting.videoLayout) private var video = 0
    @AppStorage(Setting.barPosition) private var bar = 0
    @AppStorage(Setting.playStyle) private var play = 0
    @AppStorage(Setting.headerTitle) private var headerTitle = true
    @AppStorage(Setting.headerProgress) private var headerProgress = true
    @AppStorage(Setting.headerBackground) private var headerBackground = 0
    @AppStorage(Setting.headerGlass) private var headerGlass = true
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            VStack(spacing: 0) {
                SectionLabel("Vídeo")
                Card {
                    HStack(spacing: 12) {
                        ForEach(VideoLayout.allCases, id: \.rawValue) { layout in
                            Button { video = layout.rawValue } label: {
                                VStack(spacing: 10) {
                                    LayoutDiagram(layout: layout, selected: video == layout.rawValue)
                                    Text(layout.title)
                                        .font(.system(size: 13, weight: video == layout.rawValue ? .semibold : .regular))
                                        .foregroundStyle(video == layout.rawValue ? Theme.text : Theme.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Barra de tempo")
                Card {
                    CardRow {
                        Picker("Barra de tempo", selection: $bar) {
                            Text("Embaixo").tag(0)
                            Text("Em cima").tag(1)
                            Text("Esquerda").tag(2)
                            Text("Direita").tag(3)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Botão de play")
                Card {
                    CardRow {
                        Picker("Botão de play", selection: $play) {
                            Text("Separado").tag(0)
                            Text("Junto da barra").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Cabeçalho")
                Card {
                    SettingToggle(title: "Nome da transcrição", isOn: $headerTitle)
                    CardDivider()
                    SettingToggle(title: "Quanto foi revisado", isOn: $headerProgress)
                    CardDivider()
                    SettingToggle(title: "Botões em vidro", isOn: $headerGlass)
                    CardDivider()
                    CardRow {
                        Text("Fundo")
                        Spacer(minLength: 16)
                        Picker("Fundo", selection: $headerBackground) {
                            Text("Desfoque").tag(0)
                            Text("Sólido").tag(1)
                            Text("Nenhum").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: sizeClass == .compact ? 220 : 300)
                    }
                }
            }
        }
        .settingsPage("Layout")
    }
}

/// Miniatura do layout: retângulo cheio é o vídeo, linhas são o texto.
private struct LayoutDiagram: View {
    let layout: VideoLayout
    let selected: Bool

    var body: some View {
        let video = RoundedRectangle(cornerRadius: 3).fill(selected ? Theme.text : Theme.tertiary)
        let lines = VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<4, id: \.self) { i in
                Capsule().fill(Theme.tertiary).frame(height: 3).padding(.trailing, CGFloat(i % 2) * 10)
            }
        }
        Group {
            switch layout {
            case .left: HStack(spacing: 6) { video.frame(width: 38, height: 24); lines }
            case .right: HStack(spacing: 6) { lines; video.frame(width: 38, height: 24) }
            case .top: VStack(spacing: 5) { video.frame(width: 40, height: 22); lines.frame(width: 60) }
            }
        }
        .padding(10)
        .frame(width: 112, height: 66)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.highlight))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Theme.text : .clear, lineWidth: 2))
    }
}

struct PlaybackSettings: View {
    @AppStorage(Setting.skipInterval) private var skip = 5
    @AppStorage(Setting.resumeRewind) private var rewind = 1.0
    @AppStorage(Setting.pauseWhileTyping) private var pause = false

    var body: some View {
        Group {
            VStack(spacing: 0) {
                SectionLabel("Voltar e avançar")
                Card {
                    CardRow {
                        Picker("Salto", selection: $skip) {
                            ForEach([3, 5, 10, 15], id: \.self) { Text("\($0) s").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Ao continuar depois de pausar, voltar")
                Card {
                    CardRow {
                        Picker("Voltar ao continuar", selection: $rewind) {
                            Text("Nada").tag(0.0)
                            Text("1 s").tag(1.0)
                            Text("2 s").tag(2.0)
                            Text("3 s").tag(3.0)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            }
            Card {
                SettingToggle(title: "Pausar enquanto digito", isOn: $pause)
            }
        }
        .settingsPage("Reprodução")
    }
}

struct ExportSettings: View {
    @AppStorage(Setting.exportTimecodes) private var times = true
    @AppStorage(Setting.exportSpeakers) private var speakers = true
    @AppStorage(Setting.exportMerge) private var merge = true

    var body: some View {
        Group {
            Card {
                SettingToggle(title: "Tempo no início de cada fala", isOn: $times)
                CardDivider()
                SettingToggle(title: "Nome de quem fala", isOn: $speakers)
                CardDivider()
                SettingToggle(title: "Juntar trechos seguidos da mesma pessoa", isOn: $merge)
            }
        }
        .settingsPage("Exportação")
    }

    static var current: ExportOptions {
        let d = UserDefaults.standard
        return ExportOptions(timecodes: d.bool(forKey: Setting.exportTimecodes),
                             speakers: d.bool(forKey: Setting.exportSpeakers),
                             mergeSpeakerTurns: d.bool(forKey: Setting.exportMerge))
    }
}

// MARK: Atalhos

struct ShortcutsList: View {
    private struct Item: Hashable { let keys: String; let action: String }
    private struct ShortcutGroup: Hashable { let title: String; let items: [Item] }

    private static func g(_ title: String, _ items: [(String, String)]) -> ShortcutGroup {
        ShortcutGroup(title: title, items: items.map { Item(keys: $0.0, action: $0.1) })
    }

    private let groups: [ShortcutGroup] = [
        ShortcutsList.g("Áudio", [
            ("⌘ ↩\u{FE0E}", "Tocar ou pausar"),
            ("⌘ ↑", "Voltar alguns segundos"),
            ("⌘ ↓", "Avançar alguns segundos"),
            ("⌘ −   ⌘ =", "Diminuir ou aumentar a velocidade"),
        ]),
        ShortcutsList.g("Texto", [
            ("↩\u{FE0E}", "Ir para o próximo trecho"),
            ("⌥ ↑   ⌥ ↓", "Ir para o trecho de cima ou de baixo"),
            ("⌘ J", "Ir para o trecho que está tocando agora"),
            ("⌘ D", "Marcar o trecho como revisado"),
            ("⌘ 1   ⌘ 2   ⌘ 3", "Dizer quem está falando no trecho"),
            ("⌘ F", "Buscar e trocar uma palavra no texto todo"),
            ("⌘ G", "Ir para a próxima vez que ela aparece"),
        ]),
        ShortcutsList.g("Arquivo", [
            ("⌘ N", "Nova transcrição"),
            ("⇧⌘ E", "Exportar para Word"),
            ("⌘ I", "Nome do entrevistado e dos falantes"),
            ("⌘ ,", "Ajustes"),
            ("⌘ /", "Esta lista de atalhos"),
            ("⌘ W", "Voltar para a lista de transcrições"),
        ]),
        ShortcutsList.g("Na lista de transcrições", [
            ("↑   ↓", "Escolher uma transcrição"),
            ("↩\u{FE0E}", "Abrir a escolhida"),
            ("⌘ ⌫", "Apagar a escolhida"),
        ]),
    ]

    var body: some View {
        VStack(spacing: 24) {
            ForEach(groups, id: \.self) { group in
                VStack(spacing: 0) {
                    SectionLabel(group.title)
                    Card {
                        ForEach(Array(group.items.enumerated()), id: \.offset) { index, item in
                            if index > 0 { CardDivider() }
                            HStack {
                                Text(item.action)
                                Spacer(minLength: 12)
                                Text(item.keys)
                                    .font(.system(size: 15, weight: .medium).monospaced())
                                    .foregroundStyle(Theme.secondary)
                            }
                            .font(.system(size: 16))
                            .padding(.horizontal, 18)
                            .frame(minHeight: 46)
                        }
                    }
                }
            }
        }
    }
}

struct ShortcutsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pureBlack) private var pureBlack

    var body: some View {
        NavigationStack {
            ShortcutsList()
                .settingsPage("Atalhos de teclado")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                }
        }
        .presentationSizing(.form)
        .presentationBackground(Theme.background(pureBlack))
    }
}
