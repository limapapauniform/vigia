import AVFoundation

/// Microfone e alto-falante da conversa ao vivo, com o cancelamento de eco do sistema para o professor não se ouvir.
/// Tudo que muda de estado passa pela fila `queue`; o microfone chega na thread de áudio.
final class LiveAudio: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let queue = DispatchQueue(label: "prosa.audio")
    private var outFormat = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
    private let sendFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?
    private var pending = Data()
    private var queued = 0
    private var generation = 0
    private var running = false
    private var observers: [NSObjectProtocol] = []

    private let lock = NSLock()
    private var mutedValue = false
    var muted: Bool {
        get { lock.withLock { mutedValue } }
        set { lock.withLock { mutedValue = newValue } }
    }

    /// Pedaços de 100 ms, PCM 16 bits a 16 kHz.
    var onChunk: (@Sendable (Data) -> Void)?
    var onLevel: (@Sendable (Float) -> Void)?
    var onSpeaking: (@Sendable (Bool) -> Void)?

    func start(outputRate: Double) throws {
        try queue.sync {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            outFormat = AVAudioFormat(standardFormatWithSampleRate: outputRate, channels: 1)!
            try? engine.inputNode.setVoiceProcessingEnabled(true)
            engine.attach(node)
            running = true
            try connectAndRun()
        }
        let center = NotificationCenter.default
        // Fone conectado ou removido: o formato do microfone muda e o motor de áudio para.
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            self?.restart()
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.ended.rawValue { self?.restart() }
        })
    }

    private func restart() {
        queue.async { [self] in
            guard running else { return }
            engine.stop()
            generation += 1
            queued = 0
            onSpeaking?(false)
            try? AVAudioSession.sharedInstance().setActive(true)
            try? connectAndRun()
        }
    }

    private func connectAndRun() throws {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        engine.connect(node, to: engine.mainMixerNode, format: outFormat)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let mono = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1) else {
            throw APIError(status: 0, message: "O microfone não está disponível.")
        }
        converter = AVAudioConverter(from: mono, to: sendFormat)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.capture(buffer, mono: mono)
        }
        engine.prepare()
        try engine.start()
        node.play()
    }

    private func capture(_ buffer: AVAudioPCMBuffer, mono: AVAudioFormat) {
        let n = Int(buffer.frameLength)
        guard n > 0, let source = buffer.floatChannelData?[0],
              let copy = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength),
              let target = copy.floatChannelData?[0] else { return }
        copy.frameLength = buffer.frameLength
        let silent = muted
        var sum: Float = 0
        // Com o cancelamento de eco o microfone pode ter vários canais; a voz fica no primeiro.
        let step = buffer.format.isInterleaved ? Int(buffer.format.channelCount) : 1
        for i in 0..<n {
            let v = silent ? 0 : source[i * step]
            target[i] = v
            sum += v * v
        }
        onLevel?(min(1, sqrt(sum / Float(n)) * 6))
        queue.async { [weak self] in self?.convert(copy) }
    }

    private func convert(_ buffer: AVAudioPCMBuffer) {
        guard running, let converter, converter.inputFormat.sampleRate == buffer.format.sampleRate else { return }
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / buffer.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: sendFormat, frameCapacity: capacity) else { return }
        var given = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0, let samples = out.int16ChannelData?[0] else { return }
        pending.append(UnsafeBufferPointer(start: samples, count: Int(out.frameLength)))
        while pending.count >= 3200 {
            onChunk?(Data(pending.prefix(3200)))
            pending = Data(pending.dropFirst(3200))
        }
    }

    /// Enfileira a fala do professor.
    func play(_ pcm: Data) {
        queue.async { [self] in
            let frames = pcm.count / 2
            guard running, engine.isRunning, frames > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: AVAudioFrameCount(frames)),
                  let out = buffer.floatChannelData?[0] else { return }
            buffer.frameLength = AVAudioFrameCount(frames)
            pcm.withUnsafeBytes { raw in
                for i in 0..<frames {
                    out[i] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) / 32768
                }
            }
            let mine = generation
            queued += 1
            if queued == 1 { onSpeaking?(true) }
            node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                self?.queue.async {
                    guard let self, self.generation == mine else { return }
                    self.queued -= 1
                    if self.queued == 0 { self.onSpeaking?(false) }
                }
            }
            if !node.isPlaying { node.play() }
        }
    }

    /// Você começou a falar por cima: joga fora o que ainda ia tocar.
    func interrupt() {
        queue.async { [self] in
            guard running else { return }
            generation += 1
            queued = 0
            node.stop()
            if engine.isRunning { node.play() }
            onSpeaking?(false)
        }
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        queue.async { [self] in
            guard running else { return }
            running = false
            engine.inputNode.removeTap(onBus: 0)
            node.stop()
            engine.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
