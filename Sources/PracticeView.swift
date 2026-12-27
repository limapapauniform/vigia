import SwiftUI

enum Marks {
    static let wrong = Color(hex: 0xD9685C)
    static let unclear = Color(hex: 0xC4923A)
}

struct PackView: View {
    let pack: Pack

    var body: some View {
        PhraseList(phrases: pack.phrases) {
            Card {
                Text(pack.tip)
                    .font(.system(size: 16)).lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .navigationTitle(pack.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MyPhrasesView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var text = ""

    var body: some View {
        PhraseList(phrases: store.phrases, delete: store.remove) {
            if store.phrases.isEmpty {
                EmptyNote(icon: "text.quote", title: "Nenhuma frase ainda",
                          text: "Toque em + para escrever uma, ou salve as correções das suas conversas.")
            }
        }
        .navigationTitle("Minhas frases")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Nova frase", systemImage: "plus") { adding = true }.keyboardShortcut("n")
            }
        }
        .sheet(isPresented: $adding) {
            TextSheet(title: "Nova frase", placeholder: "Uma frase em inglês", text: $text, close: { adding = false }) {
                store.add(String(text.prefix(300)))
                text = ""
                adding = false
            }
        }
    }
}

private struct PhraseList<Top: View>: View {
    let phrases: [String]
    var delete: ((String) -> Void)?
    @ViewBuilder var top: Top
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                top
                ForEach(Array(phrases.enumerated()), id: \.element) { i, phrase in
                    NavigationLink(value: Route.practice(phrases, i)) {
                        HStack(spacing: 12) {
                            Text(phrase).font(.system(size: 18)).multilineTextAlignment(.leading)
                            Spacer(minLength: 12)
                            Percent(value: store.best(phrase))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowButton())
                    .contextMenu {
                        if let delete { Button("Apagar", systemImage: "trash", role: .destructive) { delete(phrase) } }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 12)
            .padding(.bottom, 32)
            .frame(maxWidth: Column.width)
            .frame(maxWidth: .infinity)
        }
        .background(AppBackground().ignoresSafeArea())
    }
}

struct PracticeView: View {
    let phrases: [String]
    @State private var index: Int
    @State private var practice: Practice
    @AppStorage(Setting.fontDesign) private var font = 0
    @AppStorage(Setting.textSize) private var size = 22.0
    @Environment(\.colors) private var colors
    @Environment(\.scenePhase) private var scenePhase

    init(phrases: [String], index: Int, store: Store) {
        self.phrases = phrases
        _index = State(initialValue: index)
        _practice = State(initialValue: Practice(store: store))
    }

    private var words: [String] { Compare.tokens(phrases[index]) }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    WordFlow(spacing: 8, line: 10) {
                        ForEach(Array(words.enumerated()), id: \.offset) { i, word in wordButton(i, word) }
                    }
                    feedback
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(maxWidth: Column.width, alignment: .leading)
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .center)
            }
        }
        .background(AppBackground().ignoresSafeArea())
        .safeAreaBar(edge: .bottom, spacing: 0) { bar.padding(.bottom, 8) }
        .navigationTitle("\(index + 1) de \(phrases.count)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Frase anterior", systemImage: "chevron.up") { move(-1) }
                    .disabled(index == 0).keyboardShortcut(.leftArrow, modifiers: [])
                Button("Próxima frase", systemImage: "chevron.down") { move(1) }
                    .disabled(index == phrases.count - 1).keyboardShortcut(.rightArrow, modifiers: [])
            }
        }
        .onAppear { if practice.phrase != phrases[index] { practice.open(phrases[index]) } }
        .onDisappear { practice.close() }
        .onChange(of: scenePhase) { _, p in if p == .background { practice.close() } }
        .sensoryFeedback(.impact, trigger: practice.recording)
    }

    private func move(_ d: Int) {
        guard phrases.indices.contains(index + d) else { return }
        index += d
        practice.open(phrases[index])
    }

    private func result(_ i: Int) -> WordResult? {
        guard let r = practice.results, r.indices.contains(i) else { return nil }
        return r[i]
    }

    /// Toque numa palavra para ouvir só ela.
    private func wordButton(_ i: Int, _ word: String) -> some View {
        let mark: Color? = switch result(i) {
        case .wrong, .missing: Marks.wrong
        case .unclear: Marks.unclear
        default: nil
        }
        return Button { practice.listen(word: i) } label: {
            Text(word)
                .font(.system(size: size * 1.5, weight: .medium, design: FontChoice(rawValue: font)?.design ?? .default))
                .foregroundStyle(mark ?? Theme.text)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(practice.currentWord == i ? colors.word : .clear))
                .overlay(alignment: .bottom) {
                    if let mark { Capsule().fill(mark).frame(height: 2).padding(.horizontal, 5) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ouvir só esta palavra")
    }

    @ViewBuilder private var feedback: some View {
        if let error = practice.error {
            Text(error).font(.system(size: 16)).foregroundStyle(Marks.wrong)
        } else if practice.checking {
            HStack(spacing: 10) { ProgressView(); Text("Conferindo") }
                .font(.system(size: 16)).foregroundStyle(Theme.secondary)
        } else if let results = practice.results, let score = practice.score {
            VStack(alignment: .leading, spacing: 12) {
                Text(score == 100 ? "Tudo entendido" : "\(score)% entendido")
                    .font(.system(size: 20, weight: .semibold))
                let bad = results.indices.filter { results[$0] != .good }
                if !bad.isEmpty {
                    Card {
                        ForEach(Array(bad.enumerated()), id: \.element) { n, i in
                            if n > 0 { CardDivider() }
                            Button { practice.listen(rate: 0.75, word: i) } label: {
                                CardRow {
                                    Text(Compare.clean(words[i])).fontWeight(.semibold)
                                    Text(describe(results[i])).foregroundStyle(Theme.secondary)
                                    Spacer()
                                    Image(systemName: "speaker.wave.2").foregroundStyle(Theme.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        } else {
            Text(practice.recording ? "Leia a frase e toque de novo para terminar." : "Ouça, depois grave a sua. Toque numa palavra para ouvir só ela.")
                .font(.system(size: 16)).foregroundStyle(Theme.secondary)
        }
    }

    private func describe(_ r: WordResult) -> String {
        switch r {
        case .good: ""
        case .unclear: "ficou pouco clara"
        case .wrong(let heard): "soou como “\(heard)”"
        case .missing: "não apareceu"
        }
    }

    private var bar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                Button { practice.toggleRecording() } label: {
                    Image(systemName: practice.recording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 64, height: 64)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(practice.recording ? .white : colors.playIsNeutral ? Theme.text : colors.play.onColor)
                .appGlass(in: .circle, color: practice.recording ? Marks.wrong : colors.playIsNeutral ? nil : colors.play)
                .disabled(practice.checking)
                .keyboardShortcut("r", modifiers: [])
                .accessibilityLabel(practice.recording ? "Terminar gravação" : "Gravar a minha voz")

                HStack(spacing: 0) {
                    if practice.recording {
                        LevelBars(level: practice.level).padding(.trailing, 12)
                        Text("Gravando").font(.system(size: 15, weight: .medium))
                        Spacer()
                    } else {
                        control("Ouvir", practice.playing == .model ? "stop.fill" : "play.fill") { practice.listen() }
                            .keyboardShortcut(.space, modifiers: [])
                        control("Devagar", "tortoise.fill") { practice.stop(); practice.listen(rate: 0.7) }
                            .keyboardShortcut("s", modifiers: [])
                        control("Minha voz", practice.playing == .mine ? "stop.fill" : "person.wave.2.fill") { practice.listenMine() }
                            .keyboardShortcut("v", modifiers: [])
                            .disabled(!practice.hasMine)
                            .opacity(practice.hasMine ? 1 : 0.35)
                    }
                }
                .padding(.horizontal, practice.recording ? 20 : 8)
                .frame(height: 64)
                .overlay(alignment: .top) {
                    if practice.loading { ProgressView().controlSize(.small).offset(y: -26) }
                }
                .appGlass(in: .capsule)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 560)
    }

    private func control(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(height: 20)
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Palavras em linhas que quebram, como texto corrido.
struct WordFlow: Layout {
    var spacing: CGFloat
    var line: CGFloat

    private func place(_ width: CGFloat, _ subviews: Subviews) -> (CGSize, [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0, widest: CGFloat = 0
        var points: [CGPoint] = []
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += height + line; height = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            height = max(height, size.height)
        }
        return (CGSize(width: widest, height: y + height), points)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(proposal.width ?? 600, subviews).0
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, p) in zip(subviews, place(bounds.width, subviews).1) {
            s.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
