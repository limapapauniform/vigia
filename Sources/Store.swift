import Foundation
import Observation

struct Correction: Codable, Hashable, Identifiable {
    var id = UUID()
    var original: String
    var corrected: String
    var explanation: String
}

struct Turn: Codable, Hashable, Identifiable {
    var id = UUID()
    var mine: Bool
    var text: String
    var corrections: [Correction] = []
}

struct Session: Codable, Hashable, Identifiable {
    var id = UUID()
    var date = Date()
    var title: String
    var icon: String
    var duration: Double = 0
    var turns: [Turn] = []
    var corrections: [Correction] { turns.flatMap(\.corrections) }
}

/// Conversas, frases próprias e resultados, em arquivos JSON na pasta do app.
@MainActor @Observable
final class Store {
    private struct Practice: Codable {
        var phrases: [String] = []
        var best: [String: Int] = [:]
    }

    private(set) var sessions: [Session] = []
    private var practice = Practice()
    @ObservationIgnored private let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var phrases: [String] { practice.phrases }

    /// Chave da ElevenLabs em memória; a cópia guardada fica no KeyVault.
    var key: String {
        didSet {
            guard key != oldValue else { return }
            KeyVault.write(key)
            ElevenLabs.forgetAgent()
        }
    }
    var api: ElevenLabs { ElevenLabs(key: key) }

    init() {
        key = KeyVault.read()
        sessions = read("conversas.json") ?? []
        practice = read("treino.json") ?? Practice()
        if LaunchOptions.demo { Demo.fill(self) }
    }

    private func read<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: root.appendingPathComponent(name), options: .atomic)
    }

    func save(_ session: Session) {
        if let i = sessions.firstIndex(where: { $0.id == session.id }) { sessions[i] = session } else { sessions.insert(session, at: 0) }
        write(sessions, "conversas.json")
    }

    func delete(_ session: Session) {
        sessions.removeAll { $0.id == session.id }
        write(sessions, "conversas.json")
    }

    func add(_ raw: String) {
        let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty, !practice.phrases.contains(text) else { return }
        practice.phrases.insert(text, at: 0)
        write(practice, "treino.json")
    }

    func remove(_ phrase: String) {
        practice.phrases.removeAll { $0 == phrase }
        write(practice, "treino.json")
    }

    func best(_ phrase: String) -> Int? { practice.best[phrase] }

    func record(_ score: Int, for phrase: String) {
        guard score > (practice.best[phrase] ?? -1) else { return }
        practice.best[phrase] = score
        write(practice, "treino.json")
    }

    func progress(_ phrases: [String]) -> Double {
        guard !phrases.isEmpty else { return 0 }
        return Double(phrases.filter { (best($0) ?? 0) >= 90 }.count) / Double(phrases.count)
    }
}

/// Usado só nas capturas de tela automáticas do CI.
enum LaunchOptions {
    private static let args = ProcessInfo.processInfo.arguments
    static let demo = args.contains("-demo")
    static func has(_ flag: String) -> Bool { args.contains(flag) }
}

@MainActor enum Demo {
    static let session: Session = {
        var s = Session(title: "No café", icon: "cup.and.saucer")
        s.duration = 184
        s.turns = [
            Turn(mine: false, text: "Hi there, welcome in! What can I get started for you?"),
            Turn(mine: true, text: "Hi! I want a large coffee, and I will to need oat milk.",
                 corrections: [Correction(original: "I will to need", corrected: "I'll need oat milk, please.",
                                          explanation: "Depois de “will” o verbo vem sem “to”.")]),
            Turn(mine: false, text: "Sure thing! We're actually out of oat milk right now. Would almond work for you?"),
            Turn(mine: true, text: "Yes, almond is fine. How much does it cost?"),
            Turn(mine: false, text: "That'll be five fifty. Can I get a name for the order?"),
        ]
        return s
    }()

    static func fill(_ store: Store) {
        guard store.sessions.isEmpty else { return }
        store.save(session)
        store.add("I'll need oat milk, please.")
        for (i, p) in Pack.all[0].phrases.prefix(4).enumerated() { store.record([100, 80, 92, 60][i], for: p) }
    }
}
