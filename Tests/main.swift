import Foundation

var failures = 0
func check(_ ok: Bool, _ name: String) { print(ok ? "ok   " : "FALHA", name); if !ok { failures += 1 } }
func h(_ s: String, _ c: Double = 0.95) -> [HeardWord] { s.split(separator: " ").map { HeardWord(text: String($0), confidence: c) } }

check(Compare.score(Compare.align(target: "I think it's Thursday.", heard: h("I think its Thursday"))) == 100, "frase certa")
let r = Compare.align(target: "I think it's Thursday.", heard: h("I sink it's Thursday."))
check(r == [.good, .wrong(heard: "sink"), .good, .good], "troca")
check(Compare.align(target: "The ship is big", heard: h("The is big")) == [.good, .missing, .good, .good], "faltou")
check(Compare.align(target: "The ship is big", heard: h("The the ship is is big")) == [.good, .good, .good, .good], "repetiu")
check(Compare.align(target: "Two sheep", heard: h("2 sheep")) == [.good, .good], "número")
check(Compare.align(target: "Two sheep", heard: h("two sheep", 0.3)) == [.unclear, .unclear], "pouca certeza")
check(Compare.align(target: "Two sheep", heard: []) == [.missing, .missing], "silêncio")
check(Compare.score([]) == 0, "vazio")
let w = Compare.wordTimes(characters: ["H", "i", " ", "y", "o"], starts: [0, 0.1, 0.2, 0.3, 0.4], ends: [0.1, 0.2, 0.3, 0.4, 0.5])
check(w == [0...0.2, 0.3...0.5], "tempo das palavras")
for pack in Pack.all {
    check(pack.phrases.count >= 8 && Set(pack.phrases).count == pack.phrases.count, "pacote \(pack.title)")
    check(pack.phrases.allSatisfy { $0.rangeOfCharacter(from: .decimalDigits) == nil }, "sem algarismos \(pack.title)")
}
check(Set(Pack.all.map(\.id)).count == Pack.all.count && Set(Scenario.all.map(\.id)).count == Scenario.all.count, "ids únicos")
try! AgentConfig.dump(to: "/tmp/pedidos.json")
print(failures == 0 ? "TUDO OK" : "\(failures) FALHA(S)")
exit(failures == 0 ? 0 : 1)
