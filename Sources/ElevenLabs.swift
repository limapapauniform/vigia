import Foundation
import Security

struct APIError: LocalizedError {
    var status: Int
    var message: String
    var errorDescription: String? { message }
}

/// Guarda a chave nas Chaves do iOS. Se elas não estiverem disponíveis (app sem assinatura),
/// usa um arquivo protegido dentro do app.
enum KeyVault {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.limapapauniform.prosa",
        kSecAttrAccount as String: "elevenlabs",
    ]

    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("chave")
    }

    static func read() -> String {
        var q = query
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data {
            return String(decoding: d, as: UTF8.self)
        }
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    static func write(_ key: String) {
        SecItemDelete(query as CFDictionary)
        try? FileManager.default.removeItem(at: file)
        guard !key.isEmpty else { return }
        var q = query
        q[kSecValueData as String] = Data(key.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        if SecItemAdd(q as CFDictionary, nil) != errSecSuccess {
            try? Data(key.utf8).write(to: file, options: [.atomic, .completeFileProtection])
            var url = file
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
    }
}

struct Voice: Decodable, Identifiable, Hashable {
    var voice_id: String
    var name: String
    var category: String?
    var labels: [String: String]?
    var preview_url: String?
    var id: String { voice_id }

    var shortName: String { name.components(separatedBy: " - ").first ?? name }
    var detail: String {
        let accents = ["american": "Americano", "en-american": "Americano", "british": "Britânico", "en-british": "Britânico",
                       "australian": "Australiano", "en-australian": "Australiano"]
        let genders = ["male": "masculina", "female": "feminina", "neutral": "neutra"]
        return [labels?["accent"].map { accents[$0] ?? $0.capitalized }, labels?["gender"].map { genders[$0] ?? $0 }]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

struct Subscription: Decodable {
    var character_count: Int
    var character_limit: Int
    var next_character_count_reset_unix: Double?
    var remaining: Int { max(0, character_limit - character_count) }
}

struct SpokenPhrase: Codable {
    var audio: Data
    var words: [ClosedRange<Double>]
}

/// As chamadas à API da ElevenLabs, com a chave do próprio usuário.
struct ElevenLabs {
    var key: String
    private static let base = "https://api.elevenlabs.io"

    private func request(_ path: String, method: String = "GET", query: [String: String] = [:]) -> URLRequest {
        var c = URLComponents(string: Self.base + path)!
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var r = URLRequest(url: c.url!)
        r.httpMethod = method
        r.timeoutInterval = 60
        r.setValue(key, forHTTPHeaderField: "xi-api-key")
        return r
    }

    private func send(_ r: URLRequest) async throws -> Data {
        guard !key.isEmpty else { throw APIError(status: 0, message: "Coloque sua chave da ElevenLabs em Ajustes › ElevenLabs.") }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: r)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIError(status: 0, message: "Sem conexão com a ElevenLabs. Confira a internet e tente de novo.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Self.error(status: status, data: data) }
        return data
    }

    static func error(status: Int, data: Data) -> APIError {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let detail = json?["detail"]
        let dict = detail as? [String: Any]
        let code = (dict?["status"] as? String) ?? (dict?["code"] as? String) ?? ""
        let raw = (dict?["message"] as? String) ?? (detail as? String) ?? ""
        if code.contains("quota") { return APIError(status: status, message: "Seus créditos da ElevenLabs acabaram neste mês.") }
        if code.contains("missing_permissions") {
            return APIError(status: status, message: "Falta uma permissão na sua chave. \(raw)")
        }
        switch status {
        case 401: return APIError(status: status, message: "A ElevenLabs não aceitou a chave. Confira em Ajustes › ElevenLabs.")
        case 402: return APIError(status: status, message: "Seu plano da ElevenLabs não inclui isso. Tente outra voz em Ajustes › Professor.")
        case 429: return APIError(status: status, message: "Muitos pedidos ao mesmo tempo. Espere um pouco e tente de novo.")
        default: return APIError(status: status, message: raw.isEmpty ? "A ElevenLabs respondeu com o erro \(status)." : "ElevenLabs: \(raw)")
        }
    }

    private func post(_ path: String, json: [String: Any], query: [String: String] = [:]) async throws -> Data {
        var r = request(path, method: "POST", query: query)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: json)
        return try await send(r)
    }

    // MARK: Conta e vozes

    func subscription() async throws -> Subscription {
        try JSONDecoder().decode(Subscription.self, from: try await send(request("/v1/user/subscription")))
    }

    func voices() async throws -> [Voice] {
        struct Page: Decodable { var voices: [Voice] }
        let data = try await send(request("/v2/voices", query: ["page_size": "100"]))
        return try JSONDecoder().decode(Page.self, from: data).voices
    }

    // MARK: Frases

    func speak(_ text: String, voiceID: String, rich: Bool) async throws -> SpokenPhrase {
        struct Alignment: Decodable {
            var characters: [String]
            var character_start_times_seconds: [Double]
            var character_end_times_seconds: [Double]
        }
        struct Reply: Decodable { var audio_base64: String; var alignment: Alignment? }
        let data = try await post("/v1/text-to-speech/\(voiceID)/with-timestamps",
                                  json: ["text": text, "model_id": rich ? "eleven_multilingual_v2" : "eleven_flash_v2_5"],
                                  query: ["output_format": "mp3_44100_128"])
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard let audio = Data(base64Encoded: reply.audio_base64) else {
            throw APIError(status: 0, message: "O áudio veio com defeito. Tente de novo.")
        }
        let words = reply.alignment.map {
            Compare.wordTimes(characters: $0.characters, starts: $0.character_start_times_seconds, ends: $0.character_end_times_seconds)
        } ?? []
        return SpokenPhrase(audio: audio, words: words)
    }

    func transcribe(_ file: URL) async throws -> [HeardWord] {
        struct Word: Decodable { var text: String; var type: String; var logprob: Double? }
        struct Reply: Decodable { var words: [Word]? }
        let boundary = "prosa-" + UUID().uuidString
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("model_id", "scribe_v2")
        field("language_code", "en")
        field("tag_audio_events", "false")
        field("timestamps_granularity", "word")
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"fala.m4a\"\r\nContent-Type: audio/mp4\r\n\r\n".utf8))
        body.append(try Data(contentsOf: file))
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var r = request("/v1/speech-to-text", method: "POST")
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        r.httpBody = body
        let reply = try JSONDecoder().decode(Reply.self, from: try await send(r))
        return (reply.words ?? []).filter { $0.type == "word" }.map { HeardWord(text: $0.text, confidence: exp($0.logprob ?? 0)) }
    }

    // MARK: Conversa

    private func createAgent(voiceID: String) async throws -> String {
        let tool = try JSONSerialization.jsonObject(with: try await post("/v1/convai/tools", json: AgentConfig.tool)) as? [String: Any]
        guard let toolID = tool?["id"] as? String else { throw APIError(status: 0, message: "Não consegui criar o professor. Tente de novo.") }
        let made = try JSONSerialization.jsonObject(
            with: try await post("/v1/convai/agents/create", json: AgentConfig.agent(toolID: toolID, voiceID: voiceID))) as? [String: Any]
        guard let id = made?["agent_id"] as? String else { throw APIError(status: 0, message: "Não consegui criar o professor. Tente de novo.") }
        return id
    }

    private func signedURL(agentID: String) async throws -> URL {
        let data = try await send(request("/v1/convai/conversation/get-signed-url", query: ["agent_id": agentID]))
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let s = json?["signed_url"] as? String, let url = URL(string: s) else {
            throw APIError(status: 0, message: "Não consegui abrir a conversa. Tente de novo.")
        }
        return url
    }

    static let agentKey = "professorID"
    static let agentVersionKey = "professorVersao"

    static func forgetAgent() { UserDefaults.standard.removeObject(forKey: agentKey) }

    /// Usa o professor já criado na conta; cria um na primeira conversa, ou se ele tiver sido apagado.
    func openConversation(voiceID: String) async throws -> URL {
        let d = UserDefaults.standard
        if let id = d.string(forKey: Self.agentKey), d.integer(forKey: Self.agentVersionKey) == AgentConfig.version {
            do { return try await signedURL(agentID: id) } catch let e as APIError where e.status == 404 { Self.forgetAgent() }
        }
        let id = try await createAgent(voiceID: voiceID)
        d.set(id, forKey: Self.agentKey)
        d.set(AgentConfig.version, forKey: Self.agentVersionKey)
        return try await signedURL(agentID: id)
    }
}
