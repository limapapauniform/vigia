import SwiftUI
import AVFoundation

struct EditorScreen: View {
    @Environment(Store.self) private var store
    let project: Project
    @State private var editor: Editor?

    var body: some View {
        Group {
            if let editor {
                EditorView(editor: editor)
            } else {
                AppBackground().ignoresSafeArea()
            }
        }
        .onAppear {
            if editor == nil { editor = Editor(project: project, store: store) }
            ExternalDisplay.shared.editor = editor
        }
        .onDisappear {
            if ExternalDisplay.shared.editor === editor { ExternalDisplay.shared.editor = nil }
            editor?.close()
            store.touch(project)
        }
    }
}

/// Como o texto aparece; montado uma vez a partir dos ajustes e passado para as linhas.
struct ReadingStyle {
    var font: Font.Design
    var size: CGFloat
    var spacing: CGFloat
    var column: CGFloat
    var dimInactive: Bool
    var wordHighlight: Bool
    var showSpeaker: Bool
    var showTimecodes: Bool
    var showReviewed: Bool

    var textFont: Font { .system(size: size, design: font) }
}

struct EditorView: View {
    @Bindable var editor: Editor
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: UUID?

    @AppStorage(Setting.fontDesign) private var font = 0
    @AppStorage(Setting.textSize) private var size = 19.0
    @AppStorage(Setting.lineSpacing) private var spacing = 4.0
    @AppStorage(Setting.columnWidth) private var width = 1
    @AppStorage(Setting.dimInactive) private var dimInactive = true
    @AppStorage(Setting.wordHighlight) private var wordHighlight = true
    @AppStorage(Setting.showSpeaker) private var showSpeaker = true
    @AppStorage(Setting.showTimecodes) private var showTimecodes = true
    @AppStorage(Setting.showReviewed) private var showReviewed = true
    @AppStorage(Setting.videoLayout) private var videoLayout = 0
    @AppStorage(Setting.barPosition) private var barPosition = 0
    @AppStorage(Setting.playStyle) private var playStyle = 0
    @AppStorage(Setting.headerTitle) private var headerTitle = true
    @AppStorage(Setting.headerProgress) private var headerProgress = true
    @AppStorage(Setting.headerBackground) private var headerBackground = 0
    @AppStorage(Setting.headerGlass) private var headerGlass = true
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// iPhone (ou janela estreita): vídeo sempre em cima, barra embaixo ou em cima, margens menores.
    private var phone: Bool { sizeClass == .compact }
    private var margin: CGFloat { phone ? 14 : 28 }

    private var style: ReadingStyle {
        ReadingStyle(font: FontChoice(rawValue: font)?.design ?? .default, size: size, spacing: spacing,
                     column: ColumnWidth(rawValue: width)?.points ?? 860,
                     dimInactive: dimInactive, wordHighlight: wordHighlight, showSpeaker: showSpeaker,
                     showTimecodes: showTimecodes, showReviewed: showReviewed)
    }

    private var layout: VideoLayout { VideoLayout(rawValue: videoLayout) ?? .left }
    private var barOnTop: Bool { barPosition == 1 }
    /// 2 = barra em pé à esquerda, 3 = à direita.
    private var barOnSide: Bool { barPosition >= 2 && !phone }
    private var hasVideo: Bool { editor.project.kind == .video }
    private var sideVideo: Bool { hasVideo && layout != .top && !phone }

    private var content: some View {
        GeometryReader { geo in
            if sideVideo {
                HStack(spacing: 0) {
                    if layout == .left { videoColumn(width: geo.size.width * 0.44) }
                    transcriptColumn(withBar: false)
                    if layout == .right { videoColumn(width: geo.size.width * 0.44) }
                }
            } else if hasVideo {
                VStack(spacing: 0) {
                    VideoSurface(player: editor.player.av)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: phone ? 14 : 20, style: .continuous))
                        .onTapGesture { editor.player.toggle() }
                        .frame(height: geo.size.height * (phone ? 0.3 : 0.42))
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, phone ? 14 : 0)
                        .padding(.top, barOnTop ? 0 : 12)
                        .padding(.bottom, 16)
                    transcriptColumn(withBar: true)
                        .clipped()
                }
            } else {
                transcriptColumn(withBar: true)
            }
        }
    }

    private var sideBar: some View {
        VerticalTransportBar(player: editor.player, separatePlay: playStyle == 0,
                             onSkip: { editor.perform($0 ? .forward : .back) })
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
    }

    var body: some View {
        HStack(spacing: 0) {
            if barPosition == 2 && !phone { sideBar }
            content
            if barPosition == 3 && !phone { sideBar }
        }
        .background(AppBackground().ignoresSafeArea())
        .overlay(alignment: .top) {
            if editor.showFind {
                FindBar(editor: editor, width: style.column)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: editor.showFind)
        .navigationTitle(headerTitle ? editor.project.name : "")
        .navigationSubtitle(headerProgress ? "\(Int(editor.project.progress * 100))% revisado" : "")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.text)
                .modifier(HeaderGlass(on: headerGlass, shape: Circle()))
                .accessibilityLabel("Voltar")
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 4) {
                Button {
                    if editor.showFind { editor.showFind = false } else { editor.openFind() }
                } label: {
                    TopIcon(symbol: "magnifyingglass", size: 17)
                }
                .accessibilityLabel("Buscar")
                Menu {
                    Menu {
                        ForEach(ExportFormat.allCases) { format in
                            Button(format.title) { editor.export(format) }
                        }
                    } label: {
                        Label("Exportar", systemImage: "square.and.arrow.up")
                    }
                    Button("Editar como texto", systemImage: "doc.plaintext") { editor.showRawEditor = true }
                    Button("Informações", systemImage: "info.circle") { editor.showInfo = true }
                    Divider()
                    Button("Ajustes", systemImage: "gearshape") { app.showSettings = true }
                } label: {
                    TopIcon(symbol: "ellipsis")
                }
                .menuStyle(.button)
                .accessibilityLabel("Mais")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 2)
                .modifier(HeaderGlass(on: headerGlass, shape: Capsule()))
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .focusedSceneValue(\.editor, editor)
        .onChange(of: focus) { _, id in
            editor.focusedID = id
            if let id { editor.editingID = id } else { editor.cursor = nil }
        }
        .onChange(of: editor.focusRequest) { _, request in
            if let request { focus = request.value }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { editor.saveNow() }
        }
        .onAppear {
            editor.revealActive()
            if LaunchOptions.showFind { editor.query = "anos"; editor.openFind() }
            if LaunchOptions.edit { editor.goToActive() }
            if LaunchOptions.showInfo { LaunchOptions.showInfo = false; editor.showInfo = true }
            if LaunchOptions.showRaw { LaunchOptions.showRaw = false; editor.showRawEditor = true }
        }
        .overlay {
            if LaunchOptions.monitor { ExternalRoot().ignoresSafeArea() }
        }
        .sheet(isPresented: $editor.showInfo) {
            InfoSheet(project: editor.project) { editor.changed() }
        }
        .fullScreenCover(isPresented: $editor.showRawEditor) {
            RawTextEditor(editor: editor)
        }
        .fileExporter(isPresented: $editor.exporting, document: editor.exportFile,
                      contentType: editor.exportFile?.contentType ?? .data,
                      defaultFilename: editor.project.name) { _ in }
    }

    // MARK: Colunas

    @ViewBuilder
    private func transcriptColumn(withBar requested: Bool) -> some View {
        let withBar = requested && !barOnSide
        if withBar && barOnTop {
            transcript.safeAreaBar(edge: .top, spacing: 0) {
                bar(compact: phone, horizontalPadding: margin).padding(.top, 8).padding(.bottom, 4)
            }
        } else if withBar {
            transcript.safeAreaBar(edge: .bottom, spacing: 0) {
                bar(compact: phone, horizontalPadding: margin).padding(.bottom, phone ? 4 : 12)
            }
        } else {
            transcript
        }
    }

    /// Vídeo ao lado do texto: o vídeo fica centralizado na vertical e a barra de tempo
    /// fica na mesma altura de sempre, só que com a largura da coluna do vídeo.
    private func videoColumn(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            if barOnTop && !barOnSide { bar(compact: true, horizontalPadding: 20).padding(.top, 8) }
            Spacer(minLength: 16)
            VideoSurface(player: editor.player.av)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .onTapGesture { editor.player.toggle() }
                .padding(.horizontal, 20)
            Spacer(minLength: 16)
            if !barOnTop && !barOnSide { bar(compact: true, horizontalPadding: 20).padding(.bottom, 12) }
        }
        .frame(width: width)
    }

    private func bar(compact: Bool, horizontalPadding: CGFloat = 28) -> some View {
        TransportBar(player: editor.player, separatePlay: playStyle == 0, compact: compact, phone: phone,
                     onSkip: { editor.perform($0 ? .forward : .back) })
            .frame(maxWidth: compact ? .infinity : style.column)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity)
    }

    private var transcript: some View {
        let style = self.style
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(editor.project.segments) { segment in
                        SegmentRow(
                            segment: segment,
                            isActive: segment.id == editor.activeID,
                            isEditing: segment.id == editor.editingID,
                            speaker: style.showSpeaker ? editor.project.speakerName(segment.speaker) : nil,
                            style: style,
                            focus: $focus,
                            editor: editor
                        )
                        .id(segment.id)
                    }
                }
                .frame(maxWidth: style.column)
                .padding(.horizontal, phone ? 2 : 28)
                .padding(.top, editor.showFind ? 84 : 16)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.never)
            .scrollEdgeEffectStyle(headerBackground == 1 ? .hard : .soft, for: .top)
            .scrollEdgeEffectHidden(headerBackground == 2, for: .top)
            .onChange(of: editor.scrollRequest) { _, request in
                guard let request else { return }
                withAnimation(.snappy(duration: 0.3)) {
                    proxy.scrollTo(request.value, anchor: UnitPoint(x: 0.5, y: 0.3))
                }
            }
        }
    }
}

// MARK: Trecho

struct SegmentRow: View {
    @Bindable var segment: Segment
    let isActive: Bool
    let isEditing: Bool
    let speaker: String?
    let style: ReadingStyle
    var focus: FocusState<UUID?>.Binding
    let editor: Editor
    @State private var selection: TextSelection?
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var lit: Bool { !style.dimInactive || isActive || (isEditing && focus.wrappedValue == segment.id) }

    @ViewBuilder
    private var timeButton: some View {
        Button { editor.play(segment) } label: {
            HStack(spacing: 4) {
                Text(timecode(segment.start))
                if style.showReviewed && segment.reviewed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                }
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(lit ? Theme.secondary : Theme.faded)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        Group {
            if sizeClass == .compact { phoneBody } else { wideBody }
        }
        .foregroundStyle(lit ? Theme.text : Theme.faded)
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(!style.dimInactive && isActive ? Theme.highlight : .clear)
        )
        .animation(.easeOut(duration: 0.18), value: lit)
        .contextMenu {
            Button("Tocar daqui", systemImage: "play") { editor.play(segment) }
            Button(segment.reviewed ? "Desmarcar revisado" : "Marcar como revisado", systemImage: "checkmark") {
                segment.reviewed.toggle()
                editor.changed()
            }
            Menu("Quem fala", systemImage: "person") {
                ForEach(editor.project.speakers.indices, id: \.self) { i in
                    Button(editor.project.speakers[i]) {
                        segment.speaker = segment.speaker == i ? nil : i
                        editor.changed()
                    }
                }
            }
            Divider()
            Button("Dividir no cursor", systemImage: "scissors") { editor.split() }
                .disabled(!(isEditing && focus.wrappedValue == segment.id))
            Button("Juntar com o trecho de cima", systemImage: "arrow.up.to.line") {
                editor.mergeWithPrevious(segment)
            }
        }
    }

    /// No iPhone o tempo e quem fala ficam numa linha acima do texto.
    private var phoneBody: some View {
        VStack(alignment: .leading, spacing: 3) {
            if style.showTimecodes || speaker != nil {
                HStack(spacing: 8) {
                    if style.showTimecodes { timeButton }
                    if let speaker {
                        Text(speaker)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(lit ? Theme.secondary : Theme.faded)
                    }
                }
            }
            if isEditing {
                field
            } else {
                textView
            }
        }
    }

    @ViewBuilder
    private var textView: some View {
        Group {
            if isActive && style.wordHighlight {
                SpokenText(segment: segment, player: editor.player)
            } else {
                Text(segment.text.isEmpty ? " " : segment.text)
            }
        }
        .font(style.textFont)
        .lineSpacing(style.spacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { editor.edit(segment) }
    }

    private var wideBody: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            if style.showTimecodes {
                Button { editor.play(segment) } label: {
                    HStack(spacing: 4) {
                        Text(timecode(segment.start))
                        if style.showReviewed && segment.reviewed {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                        }
                    }
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(lit ? Theme.secondary : Theme.faded)
                    .frame(width: 84, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 3) {
                if let speaker {
                    Text(speaker)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(lit ? Theme.secondary : Theme.faded)
                }
                if isEditing {
                    field
                } else {
                    Group {
                        if isActive && style.wordHighlight {
                            SpokenText(segment: segment, player: editor.player)
                        } else {
                            Text(segment.text.isEmpty ? " " : segment.text)
                        }
                    }
                    .font(style.textFont)
                    .lineSpacing(style.spacing)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { editor.edit(segment) }
                }
            }
        }
    }

    private var field: some View {
        TextField("", text: $segment.text, selection: $selection, axis: .vertical)
            .font(style.textFont)
            .lineSpacing(style.spacing)
            .focused(focus, equals: segment.id)
            .onAppear {
                if editor.pendingFocus == segment.id {
                    editor.pendingFocus = nil
                    focus.wrappedValue = segment.id
                }
            }
            .onKeyPress(keys: [.upArrow, .downArrow, .return], phases: .down) { press in
                if press.modifiers == .command {
                    switch press.key {
                    case .upArrow: editor.perform(.back)
                    case .downArrow: editor.perform(.forward)
                    default: editor.perform(.toggle)
                    }
                    return .handled
                }
                if press.modifiers == .option, press.key != .return {
                    editor.perform(press.key == .upArrow ? .previous : .next)
                    return .handled
                }
                return .ignored
            }
            .onChange(of: segment.text) { _, text in
                if text.contains("\n") {
                    segment.text = text.replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespaces)
                    editor.next()
                }
                editor.userTyped()
                editor.changed()
            }
            .onChange(of: selection) { _, value in
                guard focus.wrappedValue == segment.id,
                      let value,
                      case .selection(let range) = value.indices,
                      range.lowerBound <= segment.text.endIndex
                else { return }
                editor.cursor = segment.text[..<range.lowerBound].count
            }
    }
}

/// Trecho que está tocando, com a palavra atual marcada. Só esta view acompanha o relógio.
struct SpokenText: View {
    let segment: Segment
    let player: Player
    @Environment(\.colors) private var colors

    var body: some View {
        Text(attributed(at: player.time))
    }

    private func attributed(at t: Double) -> AttributedString {
        let tokens = segment.text.split(separator: " ")
        guard !tokens.isEmpty else { return AttributedString(" ") }

        var current = -1
        let words = segment.words
        if !words.isEmpty {
            if let k = words.lastIndex(where: { $0.start <= t + 0.03 }) {
                current = words.count == tokens.count
                    ? k
                    : min(tokens.count - 1, Int(Double(k) * Double(tokens.count) / Double(words.count)))
            }
        } else if segment.end > segment.start, t >= segment.start {
            let fraction = (t - segment.start) / (segment.end - segment.start)
            current = min(tokens.count - 1, Int(fraction * Double(tokens.count)))
        }

        var result = AttributedString()
        for (i, token) in tokens.enumerated() {
            if i > 0 { result += AttributedString(" ") }
            var piece = AttributedString(String(token))
            if i == current {
                piece.backgroundColor = colors.word
            } else if i > current {
                piece.foregroundColor = Theme.secondary
            }
            result += piece
        }
        return result
    }
}

// MARK: Barra de tempo

struct TransportBar: View {
    let player: Player
    let separatePlay: Bool
    let compact: Bool
    var phone: Bool = false
    let onSkip: (Bool) -> Void
    @State private var scrub: Double?
    @Environment(\.pureBlack) private var pureBlack
    @Environment(\.colors) private var colors
    @AppStorage(Setting.skipInterval) private var skip = 5

    var body: some View {
        GlassEffectContainer(spacing: 12) {
        HStack(spacing: phone ? 8 : 12) {
            if separatePlay {
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: phone ? 22 : 26, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: phone ? 56 : 70, height: phone ? 56 : 70)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(colors.playIsNeutral ? Theme.text : colors.play.onColor)
                .appGlass(in: .circle, color: colors.playIsNeutral ? nil : colors.play)
                .accessibilityLabel(player.isPlaying ? "Pausar" : "Tocar")
            }

            HStack(spacing: compact ? 10 : 14) {
                HStack(spacing: 0) {
                    skipButton(forward: false)
                    if !separatePlay {
                        Button { player.toggle() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(colors.playIsNeutral ? Theme.text : colors.play)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(player.isPlaying ? "Pausar" : "Tocar")
                    }
                    skipButton(forward: true)
                }
                .buttonStyle(.plain)

                if !phone || scrub != nil {
                    Text(timecode(scrub ?? player.time))
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                }

                Slider(
                    value: Binding(get: { scrub ?? player.time }, set: { scrub = $0 }),
                    in: 0...max(player.duration, 1)
                ) { editing in
                    if !editing, let target = scrub {
                        player.seek(to: target)
                        scrub = nil
                    }
                }
                .tint(colors.bar)

                if !compact {
                    Text(timecode(player.duration))
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                }

                Menu {
                    ForEach(Player.rates.reversed(), id: \.self) { r in
                        Button(rateLabel(r)) { player.setRate(r) }
                    }
                } label: {
                    Text(rateLabel(player.rate))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .frame(minWidth: 40, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .frame(height: phone ? 52 : 56)
            .appGlass(in: .capsule)
        }
        }
    }

    private func skipButton(forward: Bool) -> some View {
        let suffix = [5, 10, 15].contains(skip) ? ".\(skip)" : ""
        return Button { onSkip(forward) } label: {
            Image(systemName: (forward ? "goforward" : "gobackward") + suffix)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(forward ? "Avançar \(skip) segundos" : "Voltar \(skip) segundos")
    }
}

private struct HeaderGlass<S: Shape>: ViewModifier {
    let on: Bool
    let shape: S

    func body(content: Content) -> some View {
        if on { content.appGlass(in: shape) } else { content }
    }
}

/// Barra de tempo em pé, ao lado do texto. O começo do áudio fica em cima.
struct VerticalTransportBar: View {
    let player: Player
    let separatePlay: Bool
    let onSkip: (Bool) -> Void
    @State private var scrub: Double?
    @Environment(\.colors) private var colors
    @AppStorage(Setting.skipInterval) private var skip = 5

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 12) {
                if separatePlay {
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 70, height: 70)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(colors.playIsNeutral ? Theme.text : colors.play.onColor)
                    .appGlass(in: .circle, color: colors.playIsNeutral ? nil : colors.play)
                    .accessibilityLabel(player.isPlaying ? "Pausar" : "Tocar")
                }

                VStack(spacing: 4) {
                    skipButton(forward: false)
                    if !separatePlay {
                        Button { player.toggle() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(colors.playIsNeutral ? Theme.text : colors.play)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 70, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(player.isPlaying ? "Pausar" : "Tocar")
                    }
                    skipButton(forward: true)

                    Text(timecode(scrub ?? player.time))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                        .padding(.top, 8)

                    VerticalScrubber(value: scrub ?? player.time, total: max(player.duration, 1), tint: colors.bar,
                                     onChange: { scrub = $0 },
                                     onEnd: { player.seek(to: $0); scrub = nil })
                        .padding(.vertical, 12)

                    Text(timecode(player.duration))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)

                    Menu {
                        ForEach(Player.rates.reversed(), id: \.self) { r in
                            Button(rateLabel(r)) { player.setRate(r) }
                        }
                    } label: {
                        Text(rateLabel(player.rate))
                            .font(.system(size: 14, weight: .semibold).monospacedDigit())
                            .frame(width: 70, height: 44)
                            .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
                .padding(.vertical, 10)
                .frame(width: 70)
                .frame(maxHeight: .infinity)
                .appGlass(in: .capsule)
            }
            .foregroundStyle(Theme.text)
        }
    }

    private func skipButton(forward: Bool) -> some View {
        let suffix = [5, 10, 15].contains(skip) ? ".\(skip)" : ""
        return Button { onSkip(forward) } label: {
            Image(systemName: (forward ? "goforward" : "gobackward") + suffix)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 70, height: 40)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(forward ? "Avançar \(skip) segundos" : "Voltar \(skip) segundos")
    }
}

/// Trilho em pé: arrastar para baixo avança.
private struct VerticalScrubber: View {
    let value: Double
    let total: Double
    let tint: Color
    let onChange: (Double) -> Void
    let onEnd: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let h = max(geo.size.height, 1)
            let f = min(max(value / total, 0), 1)
            ZStack(alignment: .top) {
                Capsule().fill(Theme.tertiary.opacity(0.45)).frame(width: 5)
                Capsule().fill(tint).frame(width: 5, height: max(5, h * f))
                Capsule().fill(.white)
                    .frame(width: 26, height: 16)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .offset(y: h * f - 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { onChange(min(max($0.location.y / h, 0), 1) * total) }
                    .onEnded { onEnd(min(max($0.location.y / h, 0), 1) * total) }
            )
        }
        .frame(width: 70)
    }
}

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

// MARK: Busca

struct FindBar: View {
    @Bindable var editor: Editor
    let width: CGFloat
    @Environment(\.pureBlack) private var pureBlack
    @FocusState private var field: Field?

    private enum Field { case query, replacement }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.secondary)
            TextField("Buscar", text: $editor.query)
                .focused($field, equals: .query)
                .onSubmit { editor.findNext() }
            if !editor.query.isEmpty {
                Text("\(editor.matchCount)")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
            }
            Rectangle().fill(Theme.separator).frame(width: 1, height: 22)
            TextField("Substituir por", text: $editor.replacement)
                .focused($field, equals: .replacement)
                .onSubmit { editor.replaceAll() }
            Button {
                editor.showFind = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
        }
        .font(.system(size: 16))
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .frame(height: 56)
        .glassEffect(.regular.tint(Theme.background(pureBlack).opacity(0.85)), in: .capsule)
        .frame(maxWidth: width)
        .padding(.horizontal, 28)
        .onAppear { field = .query }
        .onChange(of: editor.findFocusRequest) { _, _ in field = .query }
    }
}

// MARK: Editor de texto cru

/// A transcrição inteira como texto simples, para editar livremente, como no TextEdit.
/// Cada fala é uma linha "[00:01:02] Entrevistado: texto"; ao salvar, tempos e falantes voltam para os trechos.
struct RawTextEditor: View {
    let editor: Editor
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pureBlack) private var pureBlack
    @Environment(\.colors) private var colors
    @AppStorage(Setting.fontDesign) private var font = 0
    @AppStorage(Setting.textSize) private var size = 19.0
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.system(size: max(size - 2, 14), design: FontChoice(rawValue: font)?.design ?? .default))
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .focused($focused)
                .frame(maxWidth: 900)
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
                .background(Theme.background(pureBlack).ignoresSafeArea())
                .navigationTitle(editor.project.name)
                .navigationSubtitle("Texto")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) {
                            editor.applyRawText(text)
                            dismiss()
                        }
                        .tint(colors.buttonIsNeutral ? Theme.text : colors.button)
                        .keyboardShortcut("s")
                    }
                }
        }
        .onAppear {
            text = editor.rawText
            focused = true
        }
    }
}

// MARK: Informações

struct InfoSheet: View {
    @Bindable var project: Project
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Sheet(title: "Informações", close: { dismiss() }) {
            VStack(spacing: 0) {
                SectionLabel("Entrevistado")
                Card {
                    CardRow { TextField("Nome", text: $project.name) }
                }
            }
            VStack(spacing: 0) {
                SectionLabel("Falantes")
                Card {
                    ForEach(project.speakers.indices, id: \.self) { i in
                        if i > 0 { CardDivider() }
                        CardRow {
                            Text("⌘\(i + 1)")
                                .font(.system(size: 14, weight: .medium).monospaced())
                                .foregroundStyle(Theme.tertiary)
                                .frame(width: 34, alignment: .leading)
                            TextField("Falante \(i + 1)", text: $project.speakers[i])
                        }
                    }
                    CardDivider()
                    Button {
                        project.speakers.append("Falante \(project.speakers.count + 1)")
                    } label: {
                        CardRow {
                            Image(systemName: "plus")
                                .foregroundStyle(Theme.secondary)
                                .frame(width: 34, alignment: .leading)
                            Text("Adicionar falante")
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onDisappear(perform: onChange)
    }
}
