import Foundation

enum TranscriptError: LocalizedError {
    case unreadable, empty

    var errorDescription: String? {
        switch self {
        case .unreadable: return "Não foi possível ler a transcrição."
        case .empty: return "A transcrição está vazia."
        }
    }
}

/// Lê transcrições em quase todo formato comum:
/// - JSON do Whisper: openai-whisper, mlx-whisper, faster-whisper, WhisperX, whisper.cpp (-oj / -ojf),
///   insanely-fast-whisper e Hugging Face ("chunks"), e o JSON exportado por este app;
/// - JSON de serviços: ElevenLabs Scribe, AssemblyAI, Deepgram;
/// - SRT, WebVTT, TSV do Whisper, LRC;
/// - TXT com [hh:mm:ss] no início das linhas, ou texto puro sem tempos.
enum TranscriptParser {
    static func parse(url: URL) throws -> [Segment] {
        let data = try Data(contentsOf: url)
        return try parse(data: data, ext: url.pathExtension.lowercased())
    }

    static func parse(data: Data, ext: String) throws -> [Segment] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw TranscriptError.unreadable
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [Segment]
        if ext == "json" || trimmed.hasPrefix("{") || trimmed.hasPrefix("[") && trimmed.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") {
            result = try parseJSON(data)
        } else if ext == "tsv" || trimmed.lowercased().hasPrefix("start\tend") {
            result = parseTSV(text)
        } else if ext == "srt" || ext == "vtt" || trimmed.contains("-->") {
            result = parseCues(text)
        } else if ext == "lrc" {
            result = parseText(text)
        } else {
            result = parseText(text)
        }
        result = result.filter { !$0.text.isEmpty }
        result.sort { $0.start < $1.start }
        for i in result.indices where result[i].end <= result[i].start {
            result[i].end = i + 1 < result.count ? max(result[i + 1].start, result[i].start) : result[i].start
        }
        guard !result.isEmpty else { throw TranscriptError.empty }
        return result
    }

    // MARK: JSON

    static func parseJSON(_ data: Data) throws -> [Segment] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { throw TranscriptError.unreadable }
        var labels: [String] = []
        func speakerIndex(_ value: Any?) -> Int? {
            guard let value else { return nil }
            let label: String
            if let s = value as? String { label = s }
            else if let n = value as? NSNumber { label = n.stringValue }
            else { return nil }
            if let i = labels.firstIndex(of: label) { return i }
            labels.append(label)
            return labels.count - 1
        }

        if let dict = root as? [String: Any] {
            // AssemblyAI: tempos em milissegundos.
            if let utterances = dict["utterances"] as? [[String: Any]], !utterances.isEmpty {
                let ms = dict["audio_duration"] != nil || dict["acoustic_model"] != nil || dict["language_model"] != nil
                    || utterances.contains { ($0["start"] as? NSNumber).map { $0.doubleValue > 3600 * 6 } ?? false }
                let scale = ms ? 0.001 : 1
                return utterances.compactMap { u in
                    guard let s = number(u["start"]) else { return nil }
                    let words = (u["words"] as? [[String: Any]] ?? []).compactMap { w -> Word? in
                        guard let ws = number(w["start"]), let we = number(w["end"]) else { return nil }
                        return Word(start: ws * scale, end: we * scale,
                                    text: ((w["text"] as? String) ?? (w["punctuated_word"] as? String) ?? (w["word"] as? String) ?? "").trimmingCharacters(in: .whitespaces))
                    }
                    let text = (u["text"] as? String) ?? (u["transcript"] as? String) ?? ""
                    return Segment(start: s * scale, end: (number(u["end"]) ?? s) * scale, text: clean(text),
                                   speaker: speakerIndex(u["speaker"]), words: words)
                }
            }
            // Deepgram.
            if let results = dict["results"] as? [String: Any] {
                if let utterances = results["utterances"] as? [[String: Any]], !utterances.isEmpty {
                    return utterances.compactMap { u in
                        guard let s = number(u["start"]) else { return nil }
                        return Segment(start: s, end: number(u["end"]) ?? s,
                                       text: clean((u["transcript"] as? String) ?? ""), speaker: speakerIndex(u["speaker"]))
                    }
                }
                if let channels = results["channels"] as? [[String: Any]],
                   let alt = (channels.first?["alternatives"] as? [[String: Any]])?.first,
                   let words = alt["words"] as? [[String: Any]] {
                    return groupWords(words.compactMap { w in
                        guard let s = number(w["start"]), let e = number(w["end"]) else { return nil }
                        let t = (w["punctuated_word"] as? String) ?? (w["word"] as? String) ?? ""
                        return RawWord(start: s, end: e, text: t, speaker: speakerIndex(w["speaker"]))
                    })
                }
            }
            // Whisper e afins: lista de segmentos.
            if let s = dict["segments"] as? [[String: Any]] { return segments(s, speakerIndex) }
            if let t = dict["transcription"] as? [[String: Any]] { return segments(t, speakerIndex) }
            if let c = dict["chunks"] as? [[String: Any]] { return segments(c, speakerIndex) }
            if let sp = dict["speakers"] as? [[String: Any]], sp.first?["timestamp"] != nil { return segments(sp, speakerIndex) }
            // ElevenLabs Scribe e outros que só trazem palavras.
            if let words = dict["words"] as? [[String: Any]] {
                let ms = dict["audio_duration"] != nil
                let scale = ms ? 0.001 : 1
                return groupWords(words.compactMap { w in
                    if let type = w["type"] as? String, type != "word" { return nil }
                    guard let s = number(w["start"]), let e = number(w["end"]) else { return nil }
                    let t = (w["text"] as? String) ?? (w["word"] as? String) ?? (w["punctuated_word"] as? String) ?? ""
                    return RawWord(start: s * scale, end: e * scale, text: t,
                                   speaker: speakerIndex(w["speaker_id"] ?? w["speaker"]))
                })
            }
        } else if let array = root as? [[String: Any]] {
            return segments(array, speakerIndex)
        }
        throw TranscriptError.unreadable
    }

    private static func segments(_ items: [[String: Any]], _ speakerIndex: (Any?) -> Int?) -> [Segment] {
        items.compactMap { item in
            var start = number(item["start"])
            var end = number(item["end"])
            if start == nil, let offsets = item["offsets"] as? [String: Any] {
                start = number(offsets["from"]).map { $0 / 1000 }
                end = number(offsets["to"]).map { $0 / 1000 }
            }
            if start == nil, let stamps = item["timestamps"] as? [String: Any] {
                start = clock(stamps["from"] as? String)
                end = clock(stamps["to"] as? String)
            }
            if start == nil, let pair = item["timestamp"] as? [Any], !pair.isEmpty {
                start = number(pair[0])
                end = pair.count > 1 ? number(pair[1]) : nil
            }
            guard let s = start else { return nil }

            var words: [Word] = []
            if let list = item["words"] as? [Any] {
                for w in list {
                    if let d = w as? [String: Any], let ws = number(d["start"]), let we = number(d["end"]) {
                        let t = (d["word"] as? String) ?? (d["text"] as? String) ?? ""
                        words.append(Word(start: ws, end: we, text: t.trimmingCharacters(in: .whitespaces)))
                    } else if let a = w as? [Any], a.count >= 3, let ws = number(a[0]), let we = number(a[1]) {
                        words.append(Word(start: ws, end: we, text: ((a[2] as? String) ?? "").trimmingCharacters(in: .whitespaces)))
                    }
                }
            }
            let text = (item["text"] as? String) ?? (item["transcript"] as? String) ?? ""
            return Segment(start: s, end: end ?? s, text: clean(text),
                           speaker: speakerIndex(item["speaker"]), words: words)
        }
    }

    struct RawWord {
        let start: Double
        let end: Double
        let text: String
        let speaker: Int?
    }

    /// Junta palavras soltas em trechos: muda de trecho quando muda o falante, numa pausa longa,
    /// ou no fim de uma frase depois de alguns segundos.
    static func groupWords(_ words: [RawWord]) -> [Segment] {
        var out: [Segment] = []
        var current: [RawWord] = []
        func flush() {
            guard let first = current.first, let last = current.last else { return }
            let text = current.map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
            out.append(Segment(start: first.start, end: last.end, text: clean(text), speaker: first.speaker,
                               words: current.map { Word(start: $0.start, end: $0.end, text: $0.text.trimmingCharacters(in: .whitespaces)) }))
            current = []
        }
        for w in words {
            if let last = current.last, let first = current.first {
                let sentenceEnd = last.text.trimmingCharacters(in: .whitespaces).last.map { ".?!…".contains($0) } ?? false
                if w.speaker != first.speaker || w.start - last.end > 1.2
                    || (sentenceEnd && last.end - first.start > 4) || last.end - first.start > 20 {
                    flush()
                }
            }
            current.append(w)
        }
        flush()
        return out
    }

    // MARK: SRT / VTT

    static func parseCues(_ text: String) -> [Segment] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var out: [Segment] = []
        var current: Segment?
        var body: [String] = []

        func flush() {
            if let c = current {
                c.text = clean(stripTags(body.joined(separator: " ")))
                out.append(c)
            }
            current = nil
            body = []
        }

        for raw in normalized.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.contains("-->") {
                flush()
                let parts = line.components(separatedBy: "-->")
                guard parts.count == 2,
                      let s = clock(parts[0]),
                      let e = clock(parts[1].trimmingCharacters(in: .whitespaces).components(separatedBy: " ").first)
                else { continue }
                current = Segment(start: s, end: e, text: "")
            } else if line.isEmpty {
                flush()
            } else if current != nil {
                body.append(line)
            }
        }
        flush()
        return out
    }

    // MARK: TSV (whisper -f tsv)

    static func parseTSV(_ text: String) -> [Segment] {
        var out: [Segment] = []
        for line in text.components(separatedBy: .newlines) {
            let cols = line.components(separatedBy: "\t")
            guard cols.count >= 3 else { continue }
            let toSeconds: (String) -> Double? = { s in
                s.contains(":") ? clock(s) : Double(s.trimmingCharacters(in: .whitespaces)).map { $0 / 1000 }
            }
            guard let s = toSeconds(cols[0]), let e = toSeconds(cols[1]) else { continue }
            out.append(Segment(start: s, end: e, text: clean(cols[2...].joined(separator: " "))))
        }
        return out
    }

    // MARK: TXT, LRC e texto puro

    static func parseText(_ text: String) -> [Segment] {
        let pattern = #"^\[?(\d{1,2}:\d{2}(?::\d{2})?(?:[.,]\d+)?)\]?\s*[-–—]?\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var out: [Segment] = []
        var sawTime = false
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            // Etiquetas de LRC como [ar:Artista] ou [ti:Título].
            if line.range(of: #"^\[[A-Za-z]+:[^\]]*\]$"#, options: .regularExpression) != nil { continue }
            if line.isEmpty {
                if !sawTime, let last = out.last, !last.text.isEmpty { out.append(Segment(start: 0, end: 0, text: "")) }
                continue
            }
            let ns = line as NSString
            if let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
               let t = clock(ns.substring(with: m.range(at: 1))) {
                sawTime = true
                out.append(Segment(start: t, end: t, text: clean(ns.substring(with: m.range(at: 2)))))
            } else if let last = out.last {
                last.text = clean(last.text + " " + line)
            } else {
                out.append(Segment(start: 0, end: 0, text: clean(line)))
            }
        }
        return out
    }

    /// Texto sem nenhum tempo: espalha os parágrafos ao longo da duração da mídia.
    static func distribute(_ segments: [Segment], over duration: Double) {
        guard duration > 0, segments.count > 0, segments.allSatisfy({ $0.start == 0 }) else { return }
        let total = Double(segments.reduce(0) { $0 + max($1.text.count, 1) })
        var t = 0.0
        for s in segments {
            let length = duration * Double(max(s.text.count, 1)) / total
            s.start = t
            s.end = t + length
            t += length
        }
    }

    // MARK: Helpers

    static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }

    static func clock(_ string: String?) -> Double? {
        guard let string else { return nil }
        let s = string.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = s.split(separator: ":").map { Double($0) }
        guard !parts.isEmpty, parts.count <= 3, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    static func clean(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func stripTags(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }
}
