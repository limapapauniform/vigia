import SwiftUI

/// Paleta única, quente como a do Claude. Tudo na interface sai daqui.
enum Theme {
    static func background(_ pureBlack: Bool) -> Color {
        dynamic(dark: pureBlack ? 0x000000 : 0x262624, light: 0xFAF9F5)
    }

    static func card(_ pureBlack: Bool) -> Color {
        dynamic(dark: pureBlack ? 0x141413 : 0x30302E, light: 0xFFFFFF)
    }

    static let text = dynamic(dark: 0xF5F4EF, light: 0x1F1E1D)
    static let secondary = dynamic(dark: 0xA6A39B, light: 0x6E6C66)
    static let tertiary = dynamic(dark: 0x6A6862, light: 0xA9A69E)
    static let faded = dynamic(dark: 0x5C5A55, light: 0xB9B6AE)
    static let separator = dynamic(dark: 0x3D3C38, light: 0xE6E3DA)
    static let highlight = dynamic(dark: 0x3A3936, light: 0xEEECE5)

    static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xff) / 255,
                green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255,
                alpha: 1)
    }
}

enum Metrics {
    /// Largura útil da coluna de texto no editor; a barra de reprodução e a busca usam a mesma.
    static let column: CGFloat = 860
    static let sheetPadding: CGFloat = 24
    static let rowHeight: CGFloat = 52
    static let corner: CGFloat = 16
}

/// Cores de destaque tiradas de "A Dictionary of Color Combinations", de Sanzo Wada.
/// Todas têm contraste de pelo menos 2,6:1 nos fundos escuro e claro.
// MARK: Ajustes

enum Setting {
    static let appearance = "aparencia"
    static let pureBlack = "fundoPreto"
    static let fontDesign = "fonte"
    static let textSize = "tamanhoTexto"
    static let lineSpacing = "espacamento"
    static let columnWidth = "largura"

    static let colorToggle = "corInterruptores"
    static let colorButton = "corBotoes"
    static let colorWord = "corPalavra"
    static let colorPlay = "corPlay"
    static let colorBar = "corBarra"

    static let dimInactive = "destacarTrecho"
    static let wordHighlight = "destacarPalavra"
    static let showSpeaker = "mostrarFalante"
    static let showTimecodes = "mostrarTempos"
    static let showReviewed = "mostrarRevisado"
    static let followAudio = "seguirAudio"

    static let skipInterval = "intervaloSalto"
    static let resumeRewind = "voltarAoRetomar"
    static let pauseWhileTyping = "pausarAoDigitar"

    static let barPosition = "posicaoBarra"
    static let playStyle = "estiloPlay"
    static let videoLayout = "layoutVideo"

    static let exportTimecodes = "exportarTempos"
    static let exportSpeakers = "exportarFalantes"
    static let exportMerge = "juntarFalas"

    static let glassClear = "vidroTransparente"
    static let glassDim = "vidroEscurecer"
    static let glassBorder = "vidroContorno"

    static let headerTitle = "cabecalhoTitulo"
    static let headerProgress = "cabecalhoProgresso"
    static let headerBackground = "cabecalhoFundo"
    static let headerGlass = "cabecalhoVidro"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            textSize: 19.0, lineSpacing: 4.0, columnWidth: 1,
            colorToggle: "sistema", colorButton: "neutro", colorWord: "neutro", colorPlay: "neutro", colorBar: "neutro",
            dimInactive: true, wordHighlight: true, showSpeaker: true, showTimecodes: true, showReviewed: true, followAudio: true,
            skipInterval: 5, resumeRewind: 1.0, pauseWhileTyping: false,
            exportTimecodes: true, exportSpeakers: true, exportMerge: true,
            glassClear: false, glassDim: 0.3, glassBorder: true,
            headerTitle: true, headerProgress: true, headerBackground: 0, headerGlass: true,
        ])
    }
}

enum FontChoice: Int, CaseIterable {
    case system, serif, rounded, mono
    var title: String { ["Sistema", "Serifada", "Arredondada", "Monoespaçada"][rawValue] }
    var design: Font.Design { [.default, .serif, .rounded, .monospaced][rawValue] }
}

enum ColumnWidth: Int, CaseIterable {
    case narrow, medium, wide
    var title: String { ["Estreita", "Média", "Larga"][rawValue] }
    var points: CGFloat { [700, 860, 1060][rawValue] }
}

enum VideoLayout: Int, CaseIterable {
    case left, right, top
    var title: String { ["Vídeo à esquerda", "Vídeo à direita", "Vídeo em cima"][rawValue] }
}

// MARK: Cores

/// Cada elemento tem sua cor: "neutro" (branco no escuro, preto no claro), as cores do sistema,
/// as de "A Dictionary of Color Combinations", de Sanzo Wada, ou qualquer cor escolhida à mão.
enum ColorChoice {
    struct Preset: Identifiable {
        let id: String
        let name: String
        let color: Color
    }

    static let presets: [Preset] = [
        Preset(id: "neutro", name: "Neutro", color: Theme.text),
        Preset(id: "sistema", name: "Verde do sistema", color: Color(uiColor: .systemGreen)),
        Preset(id: "azul", name: "Azul do sistema", color: Color(uiColor: .systemBlue)),
    ] + wada.enumerated().map { i, item in
        Preset(id: "wada:\(i)", name: item.0, color: Color(hex: item.1))
    }

    static let wada: [(String, UInt32)] = [
        ("Olympic Blue", 0x5A82B3), ("Antwarp Blue", 0x007190), ("Benzol Green", 0x00978D),
        ("Green", 0x489B6E), ("Oil Green", 0x819238), ("Khaki", 0xBC892B), ("Raw Sienna", 0xBB7125),
        ("Etruscan Red", 0xC55347), ("Old Rose", 0xD46D7A), ("Eupatorium Purple", 0xBF5892),
    ]

    static func color(_ raw: String) -> Color {
        if raw.hasPrefix("hex:"), let v = UInt32(raw.dropFirst(4), radix: 16) { return Color(hex: v) }
        return presets.first { $0.id == raw }?.color ?? Theme.text
    }

    static func name(_ raw: String) -> String {
        if raw.hasPrefix("hex:") { return "Personalizada" }
        return presets.first { $0.id == raw }?.name ?? "Neutro"
    }

    static func hex(from color: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let v = (UInt32(max(0, min(1, r)) * 255) << 16) | (UInt32(max(0, min(1, g)) * 255) << 8) | UInt32(max(0, min(1, b)) * 255)
        return "hex:" + String(format: "%06X", v)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }

    /// Branco ou preto, o que ler melhor sobre esta cor.
    var onColor: Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (0.299 * r + 0.587 * g + 0.114 * b) > 0.62 ? .black : .white
    }
}

/// Cores já resolvidas de cada elemento, distribuídas pelo ambiente.
struct AppColors {
    var toggle: Color
    var button: Color
    var word: Color
    var play: Color
    var bar: Color
    var playIsNeutral: Bool
    var buttonIsNeutral: Bool

    static let standard = AppColors(toggle: Color(uiColor: .systemGreen), button: Theme.text, word: Theme.highlight,
                                    play: Theme.text, bar: Theme.text, playIsNeutral: true, buttonIsNeutral: true)
}

extension EnvironmentValues {
    @Entry var pureBlack = false
    @Entry var colors = AppColors.standard
}

/// Lê os ajustes de aparência e cores e aplica a uma árvore de views (o app e o monitor).
struct AppEnvironment: ViewModifier {
    @AppStorage(Setting.appearance) private var appearance = 0
    @AppStorage(Setting.pureBlack) private var pureBlack = false
    @AppStorage(Setting.colorToggle) private var toggle = "sistema"
    @AppStorage(Setting.colorButton) private var button = "neutro"
    @AppStorage(Setting.colorWord) private var word = "neutro"
    @AppStorage(Setting.colorPlay) private var play = "neutro"
    @AppStorage(Setting.colorBar) private var bar = "neutro"

    func body(content: Content) -> some View {
        content
            .environment(\.pureBlack, pureBlack)
            .environment(\.colors, AppColors(
                toggle: toggle == "neutro" ? Theme.secondary : ColorChoice.color(toggle),
                button: ColorChoice.color(button),
                word: word == "neutro" ? Theme.highlight : ColorChoice.color(word).opacity(0.38),
                play: ColorChoice.color(play),
                bar: ColorChoice.color(bar),
                playIsNeutral: play == "neutro",
                buttonIsNeutral: button == "neutro"))
            .tint(Theme.text)
            .foregroundStyle(Theme.text)
            .preferredColorScheme(appearance == 1 ? .light : appearance == 2 ? .dark : nil)
    }
}

/// Botão principal (✓, play, ações): vidro tingido com a cor escolhida, ou vidro claro no modo neutro.
struct ProminentGlass: ViewModifier {
    let color: Color
    let neutral: Bool

    func body(content: Content) -> some View {
        if neutral {
            content.buttonStyle(.glassProminent).tint(Theme.text).foregroundStyle(Theme.background(false))
        } else {
            content.buttonStyle(.glassProminent).tint(color).foregroundStyle(color.onColor)
        }
    }
}

/// Vidro dos controles flutuantes (barra de tempo, play, botões do topo), segundo os ajustes.
/// Sem contorno, o Liquid Glass vira um desfoque sem a borda clara que o sistema desenha.
struct AppGlass<S: Shape>: ViewModifier {
    let shape: S
    var color: Color?
    @Environment(\.pureBlack) private var pureBlack
    @AppStorage(Setting.glassClear) private var clear = false
    @AppStorage(Setting.glassDim) private var dim = 0.3
    @AppStorage(Setting.glassBorder) private var border = true

    func body(content: Content) -> some View {
        let shade = color ?? Theme.background(pureBlack).opacity(dim)
        if border {
            content.glassEffect((clear ? Glass.clear : Glass.regular).tint(shade).interactive(), in: shape)
        } else {
            content.background {
                ZStack {
                    if clear { shape.fill(.ultraThinMaterial) } else { shape.fill(.thinMaterial) }
                    shape.fill(shade)
                }
            }
        }
    }
}

extension View {
    func appGlass<S: Shape>(in shape: S, color: Color? = nil) -> some View {
        modifier(AppGlass(shape: shape, color: color))
    }
}

/// Botões redondos e em cápsula do topo, no tamanho dos da barra do sistema.
struct TopIcon: View {
    let symbol: String
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .regular))
            .frame(width: 48, height: 44)
            .contentShape(Rectangle())
    }
}

struct AppBackground: View {
    @Environment(\.pureBlack) private var pureBlack
    var body: some View { Theme.background(pureBlack) }
}

/// Grupo de linhas com fundo de cartão, como os ajustes do iOS, mas na paleta do app.
struct Card<Content: View>: View {
    @Environment(\.pureBlack) private var pureBlack
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Theme.card(pureBlack), in: RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous)
                    .strokeBorder(Theme.separator, lineWidth: 0.5)
            )
    }
}

struct CardRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 12) { content }
            .font(.system(size: 17))
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
            .contentShape(Rectangle())
    }
}

struct CardDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(height: 0.5)
            .padding(.leading, 18)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.secondary)
            .padding(.leading, 18)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Folha no padrão do iOS 26: título no centro, X em vidro à esquerda e, quando há algo a confirmar,
/// ✓ em vidro com a cor de destaque à direita. Esc fecha, ↩ confirma. A altura se ajusta ao conteúdo.
struct Sheet<Content: View>: View {
    let title: String
    var width: CGFloat = 520
    var close: () -> Void
    var confirm: (() -> Void)?
    var confirmDisabled = false
    var busy = false
    @ViewBuilder var content: Content
    @Environment(\.pureBlack) private var pureBlack
    @Environment(\.colors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                HStack {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .medium))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Fechar")
                    Spacer()
                    if busy {
                        ProgressView().frame(width: 44, height: 44)
                    } else if let confirm {
                        Button(action: confirm) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 17, weight: .semibold))
                                .frame(width: 44, height: 44)
                        }
                        .modifier(ProminentGlass(color: colors.button, neutral: colors.buttonIsNeutral))
                        .buttonBorderShape(.circle)
                        .disabled(confirmDisabled)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityLabel("Confirmar")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 6)

            VStack(spacing: 22) { content }
                .padding(.horizontal, Metrics.sheetPadding)
                .padding(.top, 14)
                .padding(.bottom, Metrics.sheetPadding)
        }
        .frame(width: width)
        .foregroundStyle(Theme.text)
        .tint(Theme.text)
        .presentationSizing(.fitted)
        .presentationBackground(Theme.background(pureBlack))
    }
}
