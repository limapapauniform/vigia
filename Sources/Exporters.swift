import Foundation

/// Opções de exportação, também usadas pelo Word.
struct ExportOptions {
    var timecodes = true
    var speakers = true
    var mergeSpeakerTurns = true
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case docx, txt, srt, vtt, json
    var id: String { rawValue }

    var title: String {
        switch self {
        case .docx: return "Word"
        case .txt: return "Texto"
        case .srt: return "Legendas SRT"
        case .vtt: return "Legendas WebVTT"
        case .json: return "JSON (Whisper)"
        }
    }

    var fileExtension: String { rawValue }
}

/// Uma fala: trechos seguidos do mesmo falante, ou um trecho só quando não há falantes marcados.
struct Turn {
    let start: Double
    let end: Double
    let speaker: String?
    let text: String
}

enum Exporter {
    static func data(_ p: Project, format: ExportFormat, options: ExportOptions) -> Data {
        switch format {
        case .docx: return Docx.make(p, options: options)
        case .txt: return Data(text(p, options: options).utf8)
        case .srt: return Data(srt(p).utf8)
        case .vtt: return Data(vtt(p).utf8)
        case .json: return json(p)
        }
    }

    static func turns(_ p: Project, options: ExportOptions) -> [Turn] {
        let segments = p.segments.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        let speakers = options.speakers
        guard options.mergeSpeakerTurns, segments.contains(where: { $0.speaker != nil }) else {
            return segments.map {
                Turn(start: $0.start, end: $0.end, speaker: speakers ? p.speakerName($0.speaker) : nil, text: $0.text)
            }
        }
        var out: [Turn] = []
        var group: [Segment] = []
        var groupSpeaker: Int?
        func flush() {
            guard let first = group.first, let last = group.last else { return }
            out.append(Turn(start: first.start, end: last.end,
                            speaker: speakers ? p.speakerName(groupSpeaker) : nil,
                            text: group.map(\.text).joined(separator: " ")))
            group = []
        }
        for s in segments {
            if !group.isEmpty, let sp = s.speaker, sp != groupSpeaker { flush() }
            if group.isEmpty { groupSpeaker = s.speaker }
            group.append(s)
        }
        flush()
        return out
    }

    static func text(_ p: Project, options: ExportOptions) -> String {
        var lines = [p.name, ""]
        for t in turns(p, options: options) {
            var prefix = options.timecodes ? "[\(timecode(t.start))] " : ""
            if let s = t.speaker { prefix += "\(s): " }
            lines.append(prefix + t.text)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private static func cueTime(_ t: Double, separator: String) -> String {
        let ms = Int((max(0, t) * 1000).rounded())
        return String(format: "%02d:%02d:%02d%@%03d", ms / 3_600_000, (ms / 60_000) % 60, (ms / 1000) % 60, separator, ms % 1000)
    }

    static func srt(_ p: Project) -> String {
        var out = ""
        for (i, s) in p.segments.filter({ !$0.text.isEmpty }).enumerated() {
            let speaker = p.speakerName(s.speaker).map { "\($0): " } ?? ""
            out += "\(i + 1)\n\(cueTime(s.start, separator: ",")) --> \(cueTime(max(s.end, s.start + 0.5), separator: ","))\n\(speaker)\(s.text)\n\n"
        }
        return out
    }

    static func vtt(_ p: Project) -> String {
        var out = "WEBVTT\n\n"
        for s in p.segments where !s.text.isEmpty {
            let voice = p.speakerName(s.speaker).map { "<v \($0)>" } ?? ""
            out += "\(cueTime(s.start, separator: ".")) --> \(cueTime(max(s.end, s.start + 0.5), separator: "."))\n\(voice)\(s.text)\n\n"
        }
        return out
    }

    /// Mesmo formato do openai-whisper, com o falante em "speaker"; o app lê de volta.
    static func json(_ p: Project) -> Data {
        let segments: [[String: Any]] = p.segments.enumerated().map { i, s in
            var d: [String: Any] = ["id": i, "start": s.start, "end": s.end, "text": s.text]
            if let name = p.speakerName(s.speaker) { d["speaker"] = name }
            if !s.words.isEmpty {
                d["words"] = s.words.map { ["start": $0.start, "end": $0.end, "word": $0.text] }
            }
            return d
        }
        let root: [String: Any] = [
            "text": p.segments.map(\.text).joined(separator: " "),
            "language": "pt",
            "segments": segments,
        ]
        return (try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }
}

/// A transcrição como texto simples, uma fala por linha: "[00:01:02] Entrevistado: texto".
/// Serve para o editor de texto cru e volta para os trechos sem perder a sincronia.
enum RawText {
    static func make(_ p: Project) -> String {
        p.segments.map { s in
            var line = "[\(timecode(s.start))] "
            if let name = p.speakerName(s.speaker) { line += "\(name): " }
            return line + s.text
        }
        .joined(separator: "\n\n")
    }

    static func apply(_ text: String, to p: Project) {
        let pattern = #"^\[(\d{1,2}:\d{2}(?::\d{2})?(?:[.,]\d+)?)\]\s?(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }

        var pool: [Int: [Segment]] = [:]
        for s in p.segments { pool[Int(s.start.rounded(.down)), default: []].append(s) }

        var result: [Segment] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let ns = line as NSString
            guard let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                  let t = TranscriptParser.clock(ns.substring(with: m.range(at: 1)))
            else {
                if let last = result.last { last.text = TranscriptParser.clean(last.text + " " + line) }
                continue
            }
            var body = ns.substring(with: m.range(at: 2))
            var speaker: Int?
            if let colon = body.firstIndex(of: ":") {
                let name = body[..<colon].trimmingCharacters(in: .whitespaces)
                if let i = p.speakers.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                    speaker = i
                    body = String(body[body.index(after: colon)...])
                }
            }
            let key = Int(t.rounded(.down))
            let segment: Segment
            if var bucket = pool[key], !bucket.isEmpty {
                segment = bucket.removeFirst()
                pool[key] = bucket
            } else {
                segment = Segment(start: t, end: t, text: "")
            }
            let cleaned = TranscriptParser.clean(body)
            if segment.text != cleaned { segment.text = cleaned }
            segment.speaker = speaker
            result.append(segment)
        }

        result.sort { $0.start < $1.start }
        for i in result.indices {
            let next = i + 1 < result.count ? result[i + 1].start : max(p.duration, result[i].end)
            if result[i].end <= result[i].start || result[i].end > next { result[i].end = max(next, result[i].start) }
        }
        p.segments = result.isEmpty ? [Segment(start: 0, end: max(p.duration, 1), text: "")] : result
    }
}
