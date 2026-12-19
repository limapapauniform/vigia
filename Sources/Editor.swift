import SwiftUI
import Observation

struct Request<Value: Equatable>: Equatable {
    let value: Value
    let token = UUID()
}

@MainActor @Observable
final class Editor {
    @ObservationIgnored let project: Project
    @ObservationIgnored let store: Store
    @ObservationIgnored let player: Player

    private(set) var activeID: UUID?
    var focusedID: UUID?
    var editingID: UUID?
    @ObservationIgnored var pendingFocus: UUID?
    @ObservationIgnored var cursor: Int?

    var focusRequest: Request<UUID>?
    var scrollRequest: Request<UUID>?
    var findFocusRequest: Request<Int>?

    var showFind = false
    var showInfo = false
    var showRawEditor = false
    var exporting = false
    var exportFile: ExportFile?
    var query = ""
    var replacement = ""

    @ObservationIgnored private var starts: [Double] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(project: Project, store: Store) {
        self.project = project
        self.store = store
        self.player = Player(url: store.mediaURL(project))
        rebuildIndex()
        player.onTick = { [weak self] t in self?.timeChanged(t) }
        player.rewindFloor = { [weak self] t in
            guard let self else { return 0 }
            return self.project.segments.last(where: { $0.start <= t + 0.02 })?.start ?? 0
        }
        player.seek(to: project.position)
    }

    // MARK: Tempo

    private func rebuildIndex() {
        starts = project.segments.map(\.start)
        timeChanged(player.time)
    }

    private func timeChanged(_ t: Double) {
        guard !starts.isEmpty else { activeID = nil; return }
        var lo = 0, hi = starts.count - 1, found = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if starts[mid] <= t + 0.02 { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        let id = project.segments[found].id
        guard id != activeID else { return }
        activeID = id
        if focusedID == nil, player.isPlaying, UserDefaults.standard.bool(forKey: Setting.followAudio) {
            scrollRequest = Request(value: id)
        }
    }

    // MARK: Comandos de teclado

    enum Command { case toggle, back, forward, previous, next }

    @ObservationIgnored private var lastCommand: (Command, Date)?

    /// O mesmo atalho pode chegar pelo menu e pelo campo de texto; só a primeira vez conta.
    func perform(_ command: Command) {
        if let last = lastCommand, last.0 == command, Date().timeIntervalSince(last.1) < 0.08 { return }
        lastCommand = (command, Date())
        let skip = Double(max(UserDefaults.standard.integer(forKey: Setting.skipInterval), 1))
        switch command {
        case .toggle: player.toggle()
        case .back: player.skip(-skip)
        case .forward: player.skip(skip)
        case .previous: previous()
        case .next: next()
        }
    }

    // MARK: Pausar enquanto digita

    @ObservationIgnored private var typingResume: Task<Void, Never>?

    func userTyped() {
        guard UserDefaults.standard.bool(forKey: Setting.pauseWhileTyping) else { return }
        if player.isPlaying {
            player.pause()
            typingResume?.cancel()
            typingResume = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled else { return }
                self?.player.play()
                self?.typingResume = nil
            }
        } else if typingResume != nil {
            typingResume?.cancel()
            typingResume = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled else { return }
                self?.player.play()
                self?.typingResume = nil
            }
        }
    }

    // MARK: Navegação

    private func index(of id: UUID?) -> Int? {
        guard let id else { return nil }
        return project.segments.firstIndex { $0.id == id }
    }

    private var currentIndex: Int? { index(of: focusedID) ?? index(of: activeID) }

    func focus(_ i: Int) {
        guard project.segments.indices.contains(i) else { return }
        let id = project.segments[i].id
        editingID = id
        pendingFocus = id
        focusRequest = Request(value: id)
        scrollRequest = Request(value: id)
    }

    func edit(_ segment: Segment) {
        editingID = segment.id
        pendingFocus = segment.id
        focusRequest = Request(value: segment.id)
    }

    func next() { focus((currentIndex ?? -1) + 1) }
    func previous() { focus(max(0, (currentIndex ?? 1) - 1)) }
    func goToActive() { focus(index(of: activeID) ?? 0) }

    func revealActive() {
        if let activeID { scrollRequest = Request(value: activeID) }
    }

    func playCurrent() {
        guard let i = currentIndex else { player.play(); return }
        player.seek(to: project.segments[i].start)
        player.play()
    }

    func play(_ segment: Segment) {
        player.seek(to: segment.start)
        player.play()
    }

    // MARK: Edição

    func markReviewed() {
        guard let i = currentIndex else { return }
        let s = project.segments[i]
        s.reviewed.toggle()
        changed()
        if s.reviewed { focus(i + 1) }
    }

    func setSpeaker(_ n: Int) {
        guard let i = currentIndex, n < project.speakers.count else { return }
        let s = project.segments[i]
        s.speaker = s.speaker == n ? nil : n
        changed()
    }

    func split() {
        guard let i = index(of: focusedID), let cursor else { return }
        let s = project.segments[i]
        let chars = Array(s.text)
        guard cursor > 0, cursor < chars.count else { return }
        let head = String(chars[..<cursor]).trimmingCharacters(in: .whitespaces)
        let tail = String(chars[cursor...]).trimmingCharacters(in: .whitespaces)
        guard !head.isEmpty, !tail.isEmpty else { return }

        let wordIndex = head.split(whereSeparator: \.isWhitespace).count
        var t = s.start + (s.end - s.start) * Double(cursor) / Double(chars.count)
        if wordIndex > 0, wordIndex < s.words.count { t = s.words[wordIndex].start }
        t = min(max(t, s.start + 0.01), max(s.end - 0.01, s.start + 0.01))

        let tailSegment = Segment(start: t, end: s.end, text: tail, speaker: s.speaker,
                                  words: s.words.filter { $0.start >= t })
        s.text = head
        s.end = t
        s.words = s.words.filter { $0.start < t }
        s.reviewed = false
        project.segments.insert(tailSegment, at: i + 1)
        rebuildIndex()
        changed()
        focus(i + 1)
    }

    func mergeWithPrevious() {
        guard let i = index(of: focusedID) else { return }
        merge(at: i)
    }

    func mergeWithPrevious(_ segment: Segment) {
        guard let i = index(of: segment.id) else { return }
        merge(at: i)
    }

    private func merge(at i: Int) {
        guard i > 0, project.segments.indices.contains(i) else { return }
        let previous = project.segments[i - 1]
        let current = project.segments[i]
        previous.text = [previous.text, current.text].filter { !$0.isEmpty }.joined(separator: " ")
        previous.end = max(previous.end, current.end)
        previous.words += current.words
        previous.reviewed = previous.reviewed && current.reviewed
        project.segments.remove(at: i)
        rebuildIndex()
        changed()
        focus(i - 1)
    }

    // MARK: Busca

    private let searchOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    var matchCount: Int {
        guard !query.isEmpty else { return 0 }
        return project.segments.reduce(0) { total, s in
            var n = 0
            var rest = s.text[...]
            while let r = rest.range(of: query, options: searchOptions) {
                n += 1
                rest = rest[r.upperBound...]
            }
            return total + n
        }
    }

    func openFind() {
        showFind = true
        findFocusRequest = Request(value: 0)
    }

    func findNext() {
        guard !query.isEmpty else { return }
        let n = project.segments.count
        let start = (currentIndex ?? -1) + 1
        for k in 0..<n {
            let i = (start + k) % n
            if project.segments[i].text.range(of: query, options: searchOptions) != nil {
                focus(i)
                return
            }
        }
    }

    @discardableResult
    func replaceAll() -> Int {
        guard !query.isEmpty else { return 0 }
        var total = 0
        for s in project.segments {
            var result = ""
            var rest = s.text[...]
            var n = 0
            while let r = rest.range(of: query, options: searchOptions) {
                result += rest[..<r.lowerBound]
                result += replacement
                rest = rest[r.upperBound...]
                n += 1
            }
            if n > 0 {
                result += rest
                s.text = result
                total += n
            }
        }
        if total > 0 { changed() }
        return total
    }

    // MARK: Arquivo

    func export(_ format: ExportFormat) {
        saveNow()
        exportFile = ExportFile(data: Exporter.data(project, format: format, options: ExportSettings.current),
                                format: format)
        exporting = true
    }

    var rawText: String { RawText.make(project) }

    func applyRawText(_ text: String) {
        RawText.apply(text, to: project)
        editingID = nil
        focusRequest = nil
        rebuildIndex()
        changed()
    }

    func changed() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        project.position = player.time
        store.save(project)
    }

    func close() {
        saveNow()
        player.teardown()
    }
}

extension FocusedValues {
    @Entry var editor: Editor?
}
