import SwiftUI

@main
struct ProsaApp: App {
    @State private var store: Store

    init() {
        Setting.registerDefaults()
        _store = State(initialValue: Store())
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .modifier(AppEnvironment())
                .environment(\.locale, Locale(identifier: "pt_BR"))
        }
    }
}

enum Route: Hashable {
    case pack(String)
    case phrases
    case practice([String], Int)
    case session(UUID)
}

func clock(_ t: Double) -> String {
    let s = max(0, Int(t))
    return String(format: "%d:%02d", s / 60, s % 60)
}

enum Column {
    static let width: CGFloat = 760
}

/// Título grande com botões em vidro à direita, como na lista do Transcritor.
struct BigHeader<Buttons: View>: View {
    let title: String
    @ViewBuilder var buttons: Buttons

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: 34, weight: .bold))
            Spacer()
            HStack(spacing: 4) { buttons }
                .buttonStyle(.plain)
                .padding(.horizontal, 2)
                .appGlass(in: .capsule)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }
}

/// Linha da lista: ícone, título, detalhe e algo à direita.
struct ListRow<Trailing: View>: View {
    let icon: String
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(2)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Destaca a linha enquanto o dedo está nela.
struct RowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(configuration.isPressed ? Theme.highlight : .clear))
            .hoverEffect(.highlight)
    }
}

struct Percent: View {
    let value: Int?
    @Environment(\.colors) private var colors

    var body: some View {
        if let value {
            if value >= 90 {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(colors.toggle)
                    .accessibilityLabel("\(value)%")
            } else {
                Text("\(value)%")
                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
            }
        }
    }
}

struct EmptyNote: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundStyle(Theme.tertiary)
                .padding(.bottom, 18)
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .padding(.bottom, 6)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 90)
        .frame(maxWidth: .infinity)
    }
}
