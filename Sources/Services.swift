import Foundation

struct ServiceError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Net {
    static func data(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func formBody(_ params: [(String, String)]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let text = params
            .map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&")
        return Data(text.utf8)
    }

    static func basicAuth(_ user: String, _ password: String) -> String {
        "Basic " + Data("\(user):\(password)".utf8).base64EncodedString()
    }

    static func json(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

// MARK: - Ligação telefônica (Twilio)

final class TwilioCaller {
    private func authUser(_ c: AppConfig) -> String {
        c.twilioApiKeySid.isEmpty ? c.twilioAccountSid : c.twilioApiKeySid
    }

    /// Inicia uma ligação que fala `message` em português. Retorna o SID da ligação.
    func placeCall(message: String, config c: AppConfig) async throws -> String {
        guard let url = URL(string: "https://api.twilio.com/2010-04-01/Accounts/\(c.twilioAccountSid)/Calls.json") else {
            throw ServiceError("Account SID inválido")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(Net.basicAuth(authUser(c), c.twilioSecret), forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let twiml = "<Response><Pause length=\"1\"/>"
            + "<Say language=\"pt-BR\" voice=\"\(xmlEscape(c.callVoice))\" loop=\"3\">\(xmlEscape(message))</Say>"
            + "</Response>"
        request.httpBody = Net.formBody([
            ("To", c.alertPhoneNumber),
            ("From", c.twilioFromNumber),
            ("Twiml", twiml),
            ("Timeout", "45")
        ])
        let (data, status) = try await Net.data(request)
        let body = Net.json(data)
        guard (200..<300).contains(status), let sid = body?["sid"] as? String else {
            throw ServiceError("Twilio: \((body?["message"] as? String) ?? "HTTP \(status)")")
        }
        return sid
    }

    /// Status atual da ligação: queued, ringing, in-progress, completed, busy, no-answer, failed, canceled.
    func callStatus(sid: String, config c: AppConfig) async throws -> String {
        guard let url = URL(string: "https://api.twilio.com/2010-04-01/Accounts/\(c.twilioAccountSid)/Calls/\(sid).json") else {
            throw ServiceError("SID inválido")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(Net.basicAuth(authUser(c), c.twilioSecret), forHTTPHeaderField: "Authorization")
        let (data, status) = try await Net.data(request)
        guard (200..<300).contains(status), let s = Net.json(data)?["status"] as? String else {
            throw ServiceError("Twilio status HTTP \(status)")
        }
        return s
    }

    private func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

// MARK: - Confirmação por IA (Claude)

enum AIVerdict {
    case person(String)
    case noPerson(String)
    case failed(String)
}

final class ClaudeVerifier {
    private let prompt = """
    Esta foto vem de uma câmera de segurança instalada em um estoque. Um detector automático \
    acha que há uma pessoa na imagem. Verifique com cuidado: existe uma pessoa real presente na cena? \
    Não conte cartazes, fotos, reflexos, manequins, sombras, roupas penduradas ou pilhas de caixas. \
    Responda somente com JSON no formato {"pessoa": true ou false, "descricao": "frase curta em português \
    descrevendo o que você vê"}.
    """

    func verify(jpeg: Data, config c: AppConfig) async -> AIVerdict {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else { return .failed("URL") }
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 25
            request.setValue(c.anthropicApiKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            request.setValue("application/json", forHTTPHeaderField: "content-type")

            let source: [String: String] = [
                "type": "base64",
                "media_type": "image/jpeg",
                "data": jpeg.base64EncodedString()
            ]
            let imageBlock: [String: Any] = ["type": "image", "source": source]
            let textBlock: [String: Any] = ["type": "text", "text": prompt]
            let message: [String: Any] = ["role": "user", "content": [imageBlock, textBlock]]
            let body: [String: Any] = [
                "model": c.anthropicModel,
                "max_tokens": 200,
                "messages": [message]
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, status) = try await Net.data(request)
            guard (200..<300).contains(status), let obj = Net.json(data) else {
                let apiError = (Net.json(data)?["error"] as? [String: Any])?["message"] as? String
                return .failed(apiError ?? "HTTP \(status)")
            }
            let blocks = (obj["content"] as? [[String: Any]]) ?? []
            let text = blocks.compactMap { $0["text"] as? String }.joined()
            guard let start = text.firstIndex(of: "{"),
                  let end = text.lastIndex(of: "}"),
                  start < end,
                  let parsed = Net.json(Data(text[start...end].utf8)) else {
                return .failed("resposta inesperada da IA")
            }
            let description = (parsed["descricao"] as? String) ?? ""
            guard let isPerson = parsed["pessoa"] as? Bool else {
                return .failed("resposta sem o campo 'pessoa'")
            }
            return isPerson ? .person(description) : .noPerson(description)
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}

// MARK: - Telegram (fotos e comandos)

struct TGChat: Decodable { let id: Int64 }
struct TGMessage: Decodable { let chat: TGChat; let text: String? }
struct TGUpdate: Decodable { let update_id: Int; let message: TGMessage? }
struct TGUpdates: Decodable { let ok: Bool; let result: [TGUpdate] }

final class TelegramBot {
    private func endpoint(_ token: String, _ method: String) -> URL? {
        URL(string: "https://api.telegram.org/bot\(token)/\(method)")
    }

    @discardableResult
    func send(_ text: String, chatId: String, token: String) async -> Bool {
        guard let url = endpoint(token, "sendMessage") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = ["chat_id": chatId, "text": text]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let result = try? await Net.data(request) else { return false }
        return (200..<300).contains(result.1)
    }

    @discardableResult
    func sendPhoto(_ jpeg: Data, caption: String, chatId: String, token: String) async -> Bool {
        guard let url = endpoint(token, "sendPhoto") else { return false }
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        func field(_ name: String, _ value: String) {
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        field("chat_id", chatId)
        field("caption", caption)
        append("--\(boundary)\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"vigia.jpg\"\r\n")
        append("Content-Type: image/jpeg\r\n\r\n")
        body.append(jpeg)
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 40
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        guard let result = try? await Net.data(request) else { return false }
        return (200..<300).contains(result.1)
    }

    func getUpdates(offset: Int?, timeout: Int, token: String) async throws -> [TGUpdate] {
        var method = "getUpdates?timeout=\(timeout)"
        if let offset { method += "&offset=\(offset)" }
        guard let url = endpoint(token, method) else { throw ServiceError("Token do Telegram inválido") }
        var request = URLRequest(url: url)
        request.timeoutInterval = TimeInterval(timeout + 20)
        let (data, status) = try await Net.data(request)
        guard (200..<300).contains(status) else { throw ServiceError("Telegram HTTP \(status)") }
        return try JSONDecoder().decode(TGUpdates.self, from: data).result
    }
}
