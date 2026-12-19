import Foundation
import Observation

enum MediaKind: String, Codable {
    case audio, video
}

struct Word: Codable, Hashable {
    var start: Double
    var end: Double
    var text: String
}

@Observable
final class Segment: Identifiable, Codable {
    let id: UUID
    var start: Double
    var end: Double
    var text: String
    var speaker: Int?
    var reviewed: Bool
    var words: [Word]

    init(id: UUID = UUID(), start: Double, end: Double, text: String,
         speaker: Int? = nil, reviewed: Bool = false, words: [Word] = []) {
        self.id = id
        self.start = start
        self.end = end
        self.text = text
        self.speaker = speaker
        self.reviewed = reviewed
        self.words = words
    }

    private enum CodingKeys: String, CodingKey {
        case id, start, end, text, speaker, reviewed, words
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        text = try c.decode(String.self, forKey: .text)
        speaker = try c.decodeIfPresent(Int.self, forKey: .speaker)
        reviewed = try c.decodeIfPresent(Bool.self, forKey: .reviewed) ?? false
        words = try c.decodeIfPresent([Word].self, forKey: .words) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        try c.encode(text, forKey: .text)
        try c.encodeIfPresent(speaker, forKey: .speaker)
        try c.encode(reviewed, forKey: .reviewed)
        try c.encode(words, forKey: .words)
    }
}

@Observable
final class Project: Identifiable, Codable {
    let id: UUID
    var name: String
    var mediaFile: String
    var kind: MediaKind
    var duration: Double
    var created: Date
    var modified: Date
    var speakers: [String]
    var segments: [Segment]
    var position: Double

    init(id: UUID = UUID(), name: String, mediaFile: String, kind: MediaKind, duration: Double,
         speakers: [String], segments: [Segment]) {
        self.id = id
        self.name = name
        self.mediaFile = mediaFile
        self.kind = kind
        self.duration = duration
        self.created = Date()
        self.modified = Date()
        self.speakers = speakers
        self.segments = segments
        self.position = 0
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, mediaFile, kind, duration, created, modified, speakers, segments, position
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        mediaFile = try c.decode(String.self, forKey: .mediaFile)
        kind = try c.decode(MediaKind.self, forKey: .kind)
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? 0
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        modified = try c.decodeIfPresent(Date.self, forKey: .modified) ?? Date()
        speakers = try c.decodeIfPresent([String].self, forKey: .speakers) ?? Project.defaultSpeakers
        segments = try c.decodeIfPresent([Segment].self, forKey: .segments) ?? []
        position = try c.decodeIfPresent(Double.self, forKey: .position) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(mediaFile, forKey: .mediaFile)
        try c.encode(kind, forKey: .kind)
        try c.encode(duration, forKey: .duration)
        try c.encode(created, forKey: .created)
        try c.encode(modified, forKey: .modified)
        try c.encode(speakers, forKey: .speakers)
        try c.encode(segments, forKey: .segments)
        try c.encode(position, forKey: .position)
    }

    static let defaultSpeakers = ["Entrevistador", "Entrevistado"]

    var reviewedCount: Int {
        segments.reduce(0) { $0 + ($1.reviewed ? 1 : 0) }
    }

    var progress: Double {
        segments.isEmpty ? 0 : Double(reviewedCount) / Double(segments.count)
    }

    func speakerName(_ index: Int?) -> String? {
        guard let index, speakers.indices.contains(index) else { return nil }
        let name = speakers[index].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}

func timecode(_ t: Double) -> String {
    let s = t.isFinite ? max(0, Int(t.rounded(.down))) : 0
    return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
}
