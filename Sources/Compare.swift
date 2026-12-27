import Foundation

/// Uma palavra que o reconhecimento de voz ouviu.
struct HeardWord: Codable, Hashable {
    var text: String
    var confidence: Double
}

/// O resultado de cada palavra da frase modelo.
enum WordResult: Codable, Hashable {
    case good
    /// Entendida, mas com pouca certeza.
    case unclear
    /// Entendida como outra coisa.
    case wrong(heard: String)
    case missing

    var points: Double {
        switch self {
        case .good: return 1
        case .unclear: return 0.7
        case .wrong, .missing: return 0
        }
    }
}

enum Compare {
    /// Abaixo disso a palavra foi entendida, mas o reconhecimento ficou em dúvida.
    static let unclearBelow = 0.55

    static func tokens(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Só letras e números, em minúsculas, para comparar "It's," com "its".
    static func key(_ raw: String) -> String {
        let s = String(raw.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        return numbers[s] ?? sameSound[s] ?? s
    }

    private static let numbers: [String: String] = [
        "0": "zero", "1": "one", "2": "to", "3": "three", "4": "for", "5": "five", "6": "six",
        "7": "seven", "8": "ate", "9": "nine", "10": "ten", "11": "eleven", "12": "twelve",
        "20": "twenty", "30": "thirty", "1st": "first", "2nd": "second", "3rd": "third",
    ]

    /// Palavras que soam igual não contam como erro.
    private static let sameSound: [String: String] = [
        "their": "there", "theyre": "there", "too": "to", "two": "to", "four": "for", "eight": "ate",
        "youre": "your", "hear": "here", "no": "know", "right": "write", "threw": "through",
        "whole": "hole", "wood": "would", "sea": "see", "week": "weak", "meet": "meat", "by": "buy", "bye": "buy",
        "won": "one", "sun": "son", "red": "read", "weather": "whether", "which": "witch", "ok": "okay",
    ]

    /// Alinha o que foi ouvido com a frase modelo (distância de edição por palavra).
    static func align(target: String, heard: [HeardWord]) -> [WordResult] {
        let want = tokens(target).map(key)
        let got = heard.filter { !key($0.text).isEmpty }
        let gotKeys = got.map { key($0.text) }
        let n = want.count, m = got.count
        guard n > 0 else { return [] }
        var cost = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { cost[i][0] = i * 2 }
        for j in 0...m { cost[0][j] = j * 2 }
        // Trocar custa 3 (menos que apagar e inserir), então uma palavra parecida casa com a certa.
        if m > 0 {
            for i in 1...n {
                for j in 1...m {
                    let same = want[i - 1] == gotKeys[j - 1]
                    cost[i][j] = min(cost[i - 1][j - 1] + (same ? 0 : 3), cost[i - 1][j] + 2, cost[i][j - 1] + 2)
                }
            }
        }
        var result = Array(repeating: WordResult.missing, count: n)
        var i = n, j = m
        while i > 0 {
            if j > 0 {
                let same = want[i - 1] == gotKeys[j - 1]
                if cost[i][j] == cost[i - 1][j - 1] + (same ? 0 : 3) {
                    if same {
                        result[i - 1] = got[j - 1].confidence < unclearBelow ? .unclear : .good
                    } else {
                        result[i - 1] = .wrong(heard: clean(got[j - 1].text))
                    }
                    i -= 1; j -= 1
                    continue
                }
                if cost[i][j] == cost[i][j - 1] + 2 { j -= 1; continue }
            }
            // Pontuação solta não é palavra.
            if want[i - 1].isEmpty { result[i - 1] = .good }
            i -= 1
        }
        return result
    }

    static func score(_ results: [WordResult]) -> Int {
        guard !results.isEmpty else { return 0 }
        return Int((results.map(\.points).reduce(0, +) / Double(results.count) * 100).rounded())
    }

    static func clean(_ s: String) -> String {
        s.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespaces)).lowercased()
    }

    /// Início e fim de cada palavra a partir do tempo de cada letra que a ElevenLabs devolve.
    static func wordTimes(characters: [String], starts: [Double], ends: [Double]) -> [ClosedRange<Double>] {
        var words: [ClosedRange<Double>] = []
        var from: Double?
        var to = 0.0
        for i in 0..<min(characters.count, starts.count, ends.count) {
            if characters[i].allSatisfy(\.isWhitespace) {
                if let f = from { words.append(f...max(f, to)) }
                from = nil
            } else {
                if from == nil { from = starts[i] }
                to = ends[i]
            }
        }
        if let f = from { words.append(f...max(f, to)) }
        return words
    }
}
