import SwiftUI

// Peças dos ajustes, iguais às do Transcritor.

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
                    Text(["I think this is the third time", "they went through the weather", "forecast together, and neither of", "them really believed it."][i])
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
            row("Botão principal", key: Setting.colorPlay, fallback: "neutro")
            CardDivider()
            row("Nível do microfone", key: Setting.colorBar, fallback: "neutro")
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
