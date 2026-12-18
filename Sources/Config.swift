import Foundation

/// Modo de vigilância escolhido pelo usuário.
enum ArmMode: String, Codable, CaseIterable, Identifiable {
    case auto, armed, disarmed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Horário"
        case .armed: return "Armado"
        case .disarmed: return "Desarmado"
        }
    }
}

struct ConfigError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Todas as configurações do app. Ficam salvas no próprio iPhone (UserDefaults).
struct AppConfig: Codable, Equatable {
    // Geral
    var cameraName = "estoque"

    // Ligação (Twilio)
    var twilioAccountSid = ""
    var twilioApiKeySid = ""          // opcional; se vazio, usa o Account SID
    var twilioSecret = ""             // API Key Secret (recomendado) ou Auth Token
    var twilioFromNumber = ""         // número comprado no Twilio, formato +1...
    var alertPhoneNumber = ""         // seu celular, formato +55...
    var callVoice = "Google.pt-BR-Wavenet-D"
    var callRetries = 2               // tentativas extras se você não atender

    // IA (Claude) — confirma a detecção antes de ligar
    var anthropicApiKey = ""
    var anthropicModel = "claude-haiku-5-5"
    var useAIConfirmation = true

    // Telegram — fotos do alerta e comandos remotos (opcional)
    var telegramBotToken = ""
    var telegramChatId = ""

    // Heartbeat (healthchecks.io) — avisa se o app/iPhone/internet morrer
    var healthcheckURL = ""
    var heartbeatMinutes = 2

    // Vigilância
    var armStartHour = 19             // no modo "Horário", arma a partir desta hora
    var armEndHour = 7                // ... e desarma nesta hora
    var minConfidence = 0.5
    var consecutiveHits = 2           // leituras seguidas com pessoa (2 por segundo)
    var cooldownMinutes = 10          // intervalo mínimo entre alertas
    var darkThresholdPercent = 6      // abaixo disto a imagem é considerada escura

    // Energia
    var unpluggedGraceSeconds = 60    // tempo sem carregar antes de ligar
    var lowBatteryPercent = 30        // liga de novo quando a bateria chegar aqui

    var twilioConfigured: Bool {
        !twilioAccountSid.isEmpty && !twilioSecret.isEmpty && !twilioFromNumber.isEmpty && !alertPhoneNumber.isEmpty
    }
    var telegramConfigured: Bool { !telegramBotToken.isEmpty }
    var aiConfigured: Bool { useAIConfirmation && !anthropicApiKey.isEmpty }

    static let storageKey = "vigia.config"

    static func load() -> AppConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let cfg = try? merging(json: data, into: AppConfig()) else {
            return AppConfig()
        }
        return cfg
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    /// Aplica um JSON (completo ou parcial) por cima de uma configuração existente.
    /// Chaves ausentes mantêm o valor atual; chaves desconhecidas são ignoradas.
    static func merging(json: Data, into base: AppConfig) throws -> AppConfig {
        let baseData = try JSONEncoder().encode(base)
        var dict = (try JSONSerialization.jsonObject(with: baseData) as? [String: Any]) ?? [:]
        guard let incoming = try JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            throw ConfigError(message: "O texto não é um objeto JSON { ... }.")
        }
        for (key, value) in incoming {
            if let s = value as? String {
                dict[key] = s.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                dict[key] = value
            }
        }
        let merged = try JSONSerialization.data(withJSONObject: dict)
        do {
            return try JSONDecoder().decode(AppConfig.self, from: merged)
        } catch {
            throw ConfigError(message: "Algum valor tem o tipo errado (texto onde deveria ser número, por exemplo).")
        }
    }
}
