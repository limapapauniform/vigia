import Foundation
import AVFoundation
import Observation

enum MediaError: LocalizedError {
    case unsupported
    var errorDescription: String? { "Este formato de áudio ou vídeo não abre no iPad. Converta para MP3, M4A, WAV, MP4 ou MOV." }
}

@MainActor @Observable
final class Store {
    private(set) var projects: [Project] = []
    @ObservationIgnored let root: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("Transcrições", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        load()
    }

    func folder(_ p: Project) -> URL { root.appendingPathComponent(p.id.uuidString, isDirectory: true) }
    func mediaURL(_ p: Project) -> URL { folder(p).appendingPathComponent(p.mediaFile) }
    func project(_ id: UUID) -> Project? { projects.first { $0.id == id } }

    func load() {
        let dirs = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        projects = dirs.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("projeto.json")) else { return nil }
            return try? decoder.decode(Project.self, from: data)
        }
        .sorted { $0.modified > $1.modified }
    }

    func save(_ p: Project) {
        p.modified = Date()
        guard let data = try? JSONEncoder().encode(p) else { return }
        try? data.write(to: folder(p).appendingPathComponent("projeto.json"), options: .atomic)
    }

    func create(name: String, media: URL, transcript: URL?) async throws -> Project {
        let id = UUID()
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let mediaName = "midia." + (media.pathExtension.isEmpty ? "mp3" : media.pathExtension.lowercased())
        let destination = folder.appendingPathComponent(mediaName)
        do {
            try await Task.detached {
                let scoped = media.startAccessingSecurityScopedResource()
                defer { if scoped { media.stopAccessingSecurityScopedResource() } }
                try FileManager.default.copyItem(at: media, to: destination)
            }.value

            var segments: [Segment] = []
            if let transcript {
                let scoped = transcript.startAccessingSecurityScopedResource()
                defer { if scoped { transcript.stopAccessingSecurityScopedResource() } }
                segments = try TranscriptParser.parse(url: transcript)
            }

            let asset = AVURLAsset(url: destination)
            if let playable = try? await asset.load(.isPlayable), !playable {
                throw MediaError.unsupported
            }
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            let duration = seconds.isFinite ? seconds : 0
            let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []

            TranscriptParser.distribute(segments, over: duration)
            if segments.isEmpty {
                segments = [Segment(start: 0, end: max(duration, 1), text: "")]
            } else if let last = segments.last, duration > last.start, last.end < last.start + 1 {
                last.end = duration
            }

            var speakers = Project.defaultSpeakers
            let maxSpeaker = segments.compactMap(\.speaker).max() ?? -1
            while speakers.count <= maxSpeaker { speakers.append("Falante \(speakers.count + 1)") }

            let p = Project(id: id, name: name, mediaFile: mediaName,
                            kind: videoTracks.isEmpty ? .audio : .video,
                            duration: duration, speakers: speakers, segments: segments)
            save(p)
            projects.insert(p, at: 0)
            return p
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// Cria a transcrição de teste com o áudio e o JSON do Whisper que vêm dentro do app.
    func createSample() async throws -> Project {
        guard let media = Bundle.main.url(forResource: "exemplo", withExtension: "mp3"),
              let transcript = Bundle.main.url(forResource: "exemplo_transcricao", withExtension: "json")
        else { throw MediaError.unsupported }
        let p = try await create(name: "Transcrição de teste", media: media, transcript: transcript)
        for (i, s) in p.segments.enumerated() where !s.text.isEmpty {
            s.text = s.text.prefix(1).uppercased() + s.text.dropFirst()
            if i < 8 { s.speaker = i % 2 }
        }
        save(p)
        return p
    }

    func delete(_ p: Project) {
        try? FileManager.default.removeItem(at: folder(p))
        projects.removeAll { $0.id == p.id }
    }

    func touch(_ p: Project) {
        projects.sort { $0.modified > $1.modified }
    }
}
