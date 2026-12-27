import Foundation
import AVFoundation
import Observation

/// Uma conversa ao vivo com o professor, pelo WebSocket da ElevenLabs.
@MainActor @Observable
final class Conversation {
    enum Phase: Equatable { case connecting, live, ended, failed(String) }

    private(set) var phase = Phase.connecting
    private(set) var session: Session
    private(set) var speaking = false
    private(set) var level: Float = 0
    private(set) var started: Date?
    var muted = false { didSet { audio.muted = muted } }

    @ObservationIgnored let scenario: Scenario
    @ObservationIgnored private let store: Store
    @ObservationIgnored private let audio = LiveAudio()
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var lastInterrupt = -1

    init(scenario: Scenario, store: Store) {
        self.scenario = scenario
        self.store = store
        session = Session(title: scenario.title, icon: scenario.icon)
    }

    func start() {
        guard work == nil else { return }
        if LaunchOptions.demo {
            session.turns = Demo.session.turns
            started = Date().addingTimeInterval(-184)
            phase = .live
            level = 0.5
            return
        }
        work = Task { await run() }
    }

    private func run() async {
        do {
            guard await AVAudioApplication.requestRecordPermission() else {
                throw APIError(status: 0, message: "Permita o uso do microfone nos Ajustes do iOS para conversar.")
            }
            let d = UserDefaults.standard
            let voice = d.string(forKey: Setting.voiceID) ?? ""
            let url = try await store.api.openConversation(voiceID: voice)
            try Task.checkCancellation()

            let socket = URLSession.shared.webSocketTask(with: url)
            socket.maximumMessageSize = 16 << 20
            self.socket = socket
            socket.resume()
            try await send(AgentConfig.start(scenario: scenario, level: d.integer(forKey: Setting.level),
                                             corrections: d.bool(forKey: Setting.corrections), voiceID: voice,
                                             speed: d.double(forKey: Setting.speed)))
            while !Task.isCancelled {
                let message = try await socket.receive()
                let data: Data
                switch message {
                case .string(let s): data = Data(s.utf8)
                case .data(let d): data = d
                @unknown default: continue
                }
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { try await handle(json) }
            }
        } catch {
            guard phase != .ended else { return }
            let reason = socket?.closeReason.map { String(decoding: $0, as: UTF8.self) } ?? ""
            if error is APIError {
                finish(.failed(error.localizedDescription))
            } else if socket?.closeCode == .normalClosure {
                finish(.ended)
            } else if reason.localizedCaseInsensitiveContains("quota") || reason.localizedCaseInsensitiveContains("limit") {
                finish(.failed("Os minutos de conversa do seu plano da ElevenLabs acabaram."))
            } else {
                finish(.failed(reason.isEmpty ? "A conversa caiu. Confira a internet e tente de novo." : "ElevenLabs: \(reason)"))
            }
        }
    }

    private func send(_ json: [String: Any]) async throws {
        let data = try JSONSerialization.data(withJSONObject: json)
        try await socket?.send(.string(String(decoding: data, as: UTF8.self)))
    }

    private func handle(_ m: [String: Any]) async throws {
        func event(_ name: String) -> [String: Any] { m[name] as? [String: Any] ?? [:] }
        switch m["type"] as? String {
        case "conversation_initiation_metadata":
            let format = event("conversation_initiation_metadata_event")["agent_output_audio_format"] as? String ?? "pcm_16000"
            guard format.hasPrefix("pcm_"), let rate = Double(format.dropFirst(4)) else {
                throw APIError(status: 0, message: "A ElevenLabs mandou um áudio que o app não toca (\(format)).")
            }
            try startAudio(rate: rate)
            started = Date()
            phase = .live
        case "ping":
            let e = event("ping_event")
            if let id = e["event_id"] as? Int { try await send(["type": "pong", "event_id": id]) }
        case "audio":
            let e = event("audio_event")
            guard (e["event_id"] as? Int ?? Int.max) > lastInterrupt,
                  let b64 = e["audio_base_64"] as? String, let pcm = Data(base64Encoded: b64) else { return }
            audio.play(pcm)
        case "interruption":
            lastInterrupt = event("interruption_event")["event_id"] as? Int ?? lastInterrupt
            audio.interrupt()
        case "user_transcript":
            add(mine: true, event("user_transcription_event")["user_transcript"] as? String)
        case "agent_response":
            add(mine: false, event("agent_response_event")["agent_response"] as? String)
        case "agent_response_correction":
            // O professor foi interrompido: fica só o que ele chegou a dizer.
            let e = event("agent_response_correction_event")
            if let text = e["corrected_agent_response"] as? String,
               let i = session.turns.lastIndex(where: { !$0.mine }) {
                let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { session.turns.remove(at: i) } else { session.turns[i].text = t }
            }
        case "client_tool_call":
            let call = event("client_tool_call")
            guard call["tool_name"] as? String == AgentConfig.toolName, let p = call["parameters"] as? [String: Any],
                  let original = p["original"] as? String, let corrected = p["corrected"] as? String,
                  let i = session.turns.lastIndex(where: \.mine) else { return }
            session.turns[i].corrections.append(
                Correction(original: original, corrected: corrected, explanation: p["explanation"] as? String ?? ""))
        default: break
        }
    }

    private func add(mine: Bool, _ raw: String?) {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != "..." else { return }
        session.turns.append(Turn(mine: mine, text: text))
        keep()
    }

    private func startAudio(rate: Double) throws {
        let socket = self.socket
        audio.onChunk = { data in
            socket?.send(.string("{\"user_audio_chunk\":\"\(data.base64EncodedString())\"}")) { _ in }
        }
        audio.onLevel = { [weak self] v in Task { @MainActor in self?.level = v } }
        audio.onSpeaking = { [weak self] v in Task { @MainActor in self?.speaking = v } }
        try audio.start(outputRate: rate)
    }

    /// Salva a cada fala, para nada se perder se o app fechar. Só vale a pena guardar se você falou.
    private func keep() {
        session.duration = started.map { Date().timeIntervalSince($0) } ?? 0
        if session.turns.contains(where: \.mine), !LaunchOptions.demo { store.save(session) }
    }

    private func finish(_ next: Phase) {
        guard phase == .connecting || phase == .live else { return }
        keep()
        phase = next
        speaking = false
        level = 0
        audio.stop()
        socket?.cancel(with: .normalClosure, reason: nil)
        work?.cancel()
    }

    func end() { finish(.ended) }
}
