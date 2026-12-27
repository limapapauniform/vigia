import Foundation
import AVFoundation
import CryptoKit
import Observation

/// Ouvir a frase modelo, gravar a sua e comparar.
@MainActor @Observable
final class Practice: NSObject, AVAudioPlayerDelegate {
    enum Source { case model, mine }

    private(set) var phrase = ""
    private(set) var loading = false
    private(set) var checking = false
    private(set) var recording = false
    private(set) var playing: Source?
    private(set) var currentWord: Int?
    private(set) var level: Float = 0
    private(set) var results: [WordResult]?
    private(set) var hasMine = false
    var error: String?

    @ObservationIgnored private let store: Store
    @ObservationIgnored private var model: SpokenPhrase?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var stopAt: Double?
    @ObservationIgnored private let mineURL = FileManager.default.temporaryDirectory.appendingPathComponent("minha.m4a")

    init(store: Store) { self.store = store }

    var score: Int? { results.map(Compare.score) }
    static let maxSeconds = 25.0

    func open(_ text: String) {
        close()
        phrase = text
        model = nil
        results = nil
        hasMine = false
        loading = false
        checking = false
        error = nil
        if LaunchOptions.demo, LaunchOptions.has("-resultado") {
            results = Compare.align(target: text, heard: ["I", "sink", "it's", "Thursday"].map { HeardWord(text: $0, confidence: 0.9) })
            hasMine = true
        }
    }

    func close() {
        stop()
        if recording { recorder?.stop(); recorder = nil; recording = false }
    }

    // MARK: Ouvir

    private var cacheURL: URL {
        let d = UserDefaults.standard
        let id = [d.string(forKey: Setting.voiceID) ?? "", d.bool(forKey: Setting.richVoice) ? "m" : "f", phrase].joined(separator: "|")
        let name = SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Frases")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    /// Cada frase só gasta créditos uma vez por voz; depois toca do aparelho.
    private func loadModel() async throws -> SpokenPhrase {
        if let model { return model }
        let url = cacheURL, text = phrase
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(SpokenPhrase.self, from: data) {
            model = saved
            return saved
        }
        let d = UserDefaults.standard
        let made = try await store.api.speak(text, voiceID: d.string(forKey: Setting.voiceID) ?? "", rich: d.bool(forKey: Setting.richVoice))
        if let data = try? JSONEncoder().encode(made) { try? data.write(to: url, options: .atomic) }
        if phrase == text { model = made }
        return made
    }

    func listen(rate: Float = 1, word: Int? = nil) {
        guard !recording, !loading else { return }
        if playing == .model, word == nil { stop(); return }
        stop()
        let text = phrase
        error = nil
        loading = true
        Task {
            defer { if phrase == text { loading = false } }
            do {
                let m = try await loadModel()
                guard phrase == text, !recording else { return }
                var from = 0.0, to: Double?
                if let word, m.words.indices.contains(word) {
                    from = max(0, m.words[word].lowerBound - 0.04)
                    to = m.words[word].upperBound + 0.06
                }
                try play(AVAudioPlayer(data: m.audio), source: .model, rate: rate, from: from, to: to)
            } catch {
                if phrase == text { self.error = error.localizedDescription }
            }
        }
    }

    func listenMine() {
        guard !recording, hasMine else { return }
        if playing == .mine { stop(); return }
        stop()
        do { try play(AVAudioPlayer(contentsOf: mineURL), source: .mine, rate: 1, from: 0, to: nil) } catch { self.error = "Não consegui tocar a sua gravação." }
    }

    private func play(_ p: AVAudioPlayer, source: Source, rate: Float, from: Double, to: Double?) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        p.delegate = self
        p.enableRate = true
        p.rate = rate
        p.currentTime = from
        stopAt = to
        player = p
        p.play()
        playing = source
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let p = self.player else { return }
                if let end = self.stopAt, p.currentTime >= end { self.stop(); return }
                if source == .model, let words = self.model?.words {
                    let i = words.lastIndex { $0.lowerBound <= p.currentTime + 0.03 }
                    if i != self.currentWord { self.currentWord = i }
                }
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        player?.stop()
        player = nil
        playing = nil
        currentWord = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in if let p = self.player, ObjectIdentifier(p) == id { self.stop() } }
    }

    // MARK: Gravar

    func toggleRecording() {
        if recording { finishRecording() } else if !checking { Task { await record() } }
    }

    private func record() async {
        stop()
        error = nil
        guard !store.key.isEmpty else { error = "Coloque sua chave da ElevenLabs em Ajustes › ElevenLabs."; return }
        guard await AVAudioApplication.requestRecordPermission() else {
            error = "Permita o uso do microfone nos Ajustes do iOS para gravar."
            return
        }
        guard !recording else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            let r = try AVAudioRecorder(url: mineURL, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            r.isMeteringEnabled = true
            guard r.record() else { throw APIError(status: 0, message: "") }
            recorder = r
            recording = true
            results = nil
            hasMine = false
        } catch {
            self.error = "Não consegui abrir o microfone."
            return
        }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let r = self.recorder else { return }
                r.updateMeters()
                self.level = pow(10, max(-50, r.averagePower(forChannel: 0)) / 30)
                if r.currentTime >= Self.maxSeconds { self.finishRecording(); return }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func finishRecording() {
        guard let r = recorder else { return }
        let seconds = r.currentTime
        ticker?.cancel()
        ticker = nil
        r.stop()
        recorder = nil
        recording = false
        level = 0
        guard seconds > 0.4 else { error = "Ficou curto demais. Toque para gravar, leia a frase e toque de novo."; return }
        hasMine = true
        checking = true
        let text = phrase
        Task {
            defer { if phrase == text { checking = false } }
            do {
                let heard = try await store.api.transcribe(mineURL)
                guard phrase == text else { return }
                if heard.isEmpty { error = "Não ouvi nenhuma palavra. Tente mais perto do microfone."; return }
                let r = Compare.align(target: text, heard: heard)
                results = r
                store.record(Compare.score(r), for: text)
            } catch {
                if phrase == text { self.error = error.localizedDescription }
            }
        }
    }
}
