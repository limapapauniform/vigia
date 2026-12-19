import AVFoundation
import Observation

@MainActor @Observable
final class Player {
    @ObservationIgnored let av: AVPlayer
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var rate: Float = 1

    @ObservationIgnored var onTick: ((Double) -> Void)?
    /// Até onde o "voltar ao continuar" pode ir: o começo do trecho atual, para o destaque não pular para o de cima.
    @ObservationIgnored var rewindFloor: ((Double) -> Double)?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var resumeRewind = false
    /// Enquanto um salto não termina, o AVPlayer ainda manda o tempo antigo; esses avisos são ignorados
    /// para o trecho ativo não pular para trás e para a frente (o "piscar" ao dar play).
    @ObservationIgnored private var pendingSeeks = 0

    static let rates: [Float] = [0.5, 0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.3, 1.5, 1.75, 2]

    init(url: URL) {
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = .timeDomain
        av = AVPlayer(playerItem: item)
        av.actionAtItemEnd = .pause

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)

        timeObserver = av.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30), queue: .main
        ) { [weak self] t in
            MainActor.assumeIsolated { self?.tick(t.seconds) }
        }
        statusObservation = av.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let playing = player.timeControlStatus != .paused
            Task { @MainActor in self?.isPlaying = playing }
        }
        Task { [weak self] in
            let d = (try? await item.asset.load(.duration))?.seconds ?? 0
            self?.duration = d.isFinite ? d : 0
        }
    }

    private func tick(_ t: Double) {
        guard t.isFinite, pendingSeeks == 0 else { return }
        time = t
        onTick?(t)
    }

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        if duration > 0, time >= duration - 0.1 {
            seek(to: 0)
        } else if resumeRewind {
            let back = UserDefaults.standard.double(forKey: Setting.resumeRewind)
            if back > 0 { seek(to: max(time - back, rewindFloor?(time) ?? 0)) }
        }
        resumeRewind = false
        av.playImmediately(atRate: rate)
        isPlaying = true
    }

    func pause() {
        av.pause()
        isPlaying = false
        resumeRewind = true
    }

    func seek(to t: Double) {
        let upper = duration > 0 ? duration : max(t, 0)
        let target = min(max(0, t), upper)
        resumeRewind = false
        time = target
        pendingSeeks += 1
        av.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.pendingSeeks = max(0, self.pendingSeeks - 1)
            }
        }
        onTick?(target)
    }

    func skip(_ delta: Double) { seek(to: time + delta) }

    func setRate(_ r: Float) {
        rate = r
        if isPlaying { av.rate = r }
    }

    func slower() {
        if let r = Self.rates.last(where: { $0 < rate - 0.001 }) { setRate(r) }
    }

    func faster() {
        if let r = Self.rates.first(where: { $0 > rate + 0.001 }) { setRate(r) }
    }

    func teardown() {
        av.pause()
        if let timeObserver { av.removeTimeObserver(timeObserver) }
        timeObserver = nil
        statusObservation?.invalidate()
        statusObservation = nil
        onTick = nil
    }
}

func rateLabel(_ r: Float) -> String {
    var s = String(format: "%.2f", r)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s.replacingOccurrences(of: ".", with: ",") + "×"
}
