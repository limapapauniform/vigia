import Foundation

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
var failures = 0
func check(_ ok: Bool, _ msg: String) { print(ok ? "ok   " : "FALHA", msg); if !ok { failures += 1 } }

let expected: [String: Int] = [
    "exemplo_faster_whisper.json": 0, "exemplo.srt": 2, "exemplo.vtt": 2,
    "exemplo.txt": 3, "exemplo_openai.json": 2, "exemplo_whispercpp.json": 2,
    "exemplo.tsv": 2, "exemplo.lrc": 2, "exemplo_chunks.json": 2, "exemplo_elevenlabs.json": 2,
    "exemplo_assemblyai.json": 2, "exemplo_deepgram.json": 2, "exemplo_puro.txt": 2,
]
var lastProject: Project?
for (file, count) in expected.sorted(by: { $0.key < $1.key }) {
    do {
        let segs = try TranscriptParser.parse(url: dir.appendingPathComponent(file))
        if count > 0 { check(segs.count == count, "\(file): \(segs.count) trechos") } else { check(!segs.isEmpty, "\(file): \(segs.count) trechos") }
        check(segs.allSatisfy { $0.end >= $0.start }, "\(file): tempos coerentes")
        print("      ", segs.prefix(2).map { "[\(timecode($0.start))] \($0.text)" }.joined(separator: " | "))
        if file == "exemplo_openai.json" {
            check(segs[0].speaker == 0 && segs[1].speaker == 1, "falantes do WhisperX")
            check(segs[0].words.count == 3, "palavras")
        }
        if file == "exemplo.txt" { check(segs[1].text == "Segunda fala que continua na linha seguinte.", "linha continuada") }
        if file == "exemplo.vtt" { check(segs[0].text == "Como você se sente?", "tags removidas") }
        if file == "exemplo.tsv" { check(abs(segs[1].start - 2.5) < 0.001, "TSV em milissegundos") }
        if file == "exemplo_assemblyai.json" { check(abs(segs[1].start - 2.6) < 0.001 && segs[1].speaker == 1, "AssemblyAI em ms com falantes") }
        if file == "exemplo_elevenlabs.json" { check(segs[0].text == "Oi, tudo bem?" && segs[1].speaker == 1, "ElevenLabs agrupado por falante") }
        if file == "exemplo_deepgram.json" { check(segs[0].text == "Bom dia.", "Deepgram") }
        if file == "exemplo_puro.txt" {
            TranscriptParser.distribute(segs, over: 60)
            check(segs[0].text == "Primeiro parágrafo sem tempo. Ainda o primeiro." && segs[1].start > 0, "texto puro distribuído")
        }
        let p = Project(name: "Ana Teste", mediaFile: "midia.mp3", kind: .audio, duration: 60,
                        speakers: Project.defaultSpeakers, segments: segs)
        lastProject = p
    } catch {
        check(false, "\(file): \(error)")
    }
}

// Exportação com falantes
let p = Project(name: "Entrevista 01 – Ana", mediaFile: "midia.mp3", kind: .audio, duration: 60,
                speakers: Project.defaultSpeakers, segments: [
                    Segment(start: 0, end: 3, text: "Bom dia, pode se apresentar?", speaker: 0),
                    Segment(start: 3, end: 8, text: "Claro, meu nome é Ana", speaker: 1),
                    Segment(start: 8, end: 12, text: "e eu tenho 19 anos <ok> & tal."),
                    Segment(start: 12, end: 15, text: "Obrigado.", speaker: 0),
                ])
let data = Docx.make(p)
try data.write(to: URL(fileURLWithPath: "/tmp/saida.docx"))
check(data.count > 500, "docx gerado (\(data.count) bytes)")
let plain = Docx.make(lastProject!)
try plain.write(to: URL(fileURLWithPath: "/tmp/saida_sem_falantes.docx"))

// Texto cru: ida e volta sem perder a sincronia
let raw = RawText.make(p)
print(raw)
let edited = raw.replacingOccurrences(of: "Obrigado.", with: "Muito obrigado.")
    + "\n\n[00:00:20] Entrevistado: Trecho novo."
let precise = p.segments[1].start
RawText.apply(edited, to: p)
check(p.segments.count == 5, "texto cru: trecho novo entrou")
check(p.segments[1].start == precise && p.segments[1].speaker == 1, "texto cru: tempos e falantes mantidos")
check(p.segments[3].text == "Muito obrigado.", "texto cru: edição aplicada")
check(p.segments[4].speaker == 1 && p.segments[4].start == 20, "texto cru: falante da linha nova")

for f in ExportFormat.allCases {
    let d = Exporter.data(p, format: f, options: ExportOptions())
    check(d.count > 50, "exportar \(f.title) (\(d.count) bytes)")
    try d.write(to: URL(fileURLWithPath: "/tmp/saida_export.\(f.fileExtension)"))
}
let back = try TranscriptParser.parse(url: URL(fileURLWithPath: "/tmp/saida_export.json"))
check(back.count == p.segments.count, "JSON exportado é lido de volta")
let backSrt = try TranscriptParser.parse(url: URL(fileURLWithPath: "/tmp/saida_export.srt"))
check(backSrt.count == p.segments.filter { !$0.text.isEmpty }.count, "SRT exportado é lido de volta")
print(Exporter.text(p, options: ExportOptions(timecodes: false, speakers: true, mergeSpeakerTurns: true)))

// Codable
let encoded = try JSONEncoder().encode(p)
let decoded = try JSONDecoder().decode(Project.self, from: encoded)
check(decoded.segments.count == p.segments.count && decoded.segments[1].speaker == 1 && decoded.name == p.name, "salvar e abrir projeto")

print(failures == 0 ? "\nTUDO OK" : "\n\(failures) FALHA(S)")
exit(failures == 0 ? 0 : 1)
