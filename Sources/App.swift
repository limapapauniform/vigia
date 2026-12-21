import SwiftUI
import UniformTypeIdentifiers

@main
struct TranscritorApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() { Setting.registerDefaults() }
    @State private var store = Store()
    @State private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(app)
                .fontDesign(.default)
        }
        .commands { AppCommands(app: app) }
    }
}

@MainActor @Observable
final class AppState {
    var path: [UUID] = []
    var importing = false
    var draft: Draft?
    var showShortcuts = false
    var showSettings = false
}

struct RootView: View {
    var body: some View {
        LibraryView()
            .modifier(AppEnvironment())
            .background(ExternalDisplayHook().frame(width: 1, height: 1).accessibilityHidden(true))
    }
}

enum Importing {
    static func type(_ ext: String, _ fallback: UTType) -> UTType { UTType(filenameExtension: ext) ?? fallback }
    static let transcripts: [UTType] = [
        .json, .plainText, .text, .tabSeparatedText, .utf8PlainText,
        type("srt", .plainText), type("vtt", .plainText), type("tsv", .plainText), type("lrc", .plainText),
    ]
    static let media: [UTType] = [.audiovisualContent, .audio, .movie, .mp3, .mpeg4Audio, .wav, .aiff, .mpeg4Movie, .quickTimeMovie]
    static let all: [UTType] = media + transcripts

    static func isMedia(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension.lowercased())?.conforms(to: .audiovisualContent) ?? false
    }
}

struct Draft: Identifiable {
    let id = UUID()
    var media: URL?
    var transcript: URL?
    var name = ""

    init(urls: [URL]) {
        for url in urls {
            if Importing.isMedia(url) {
                if media == nil { media = url }
            } else if transcript == nil {
                transcript = url
            }
        }
        name = (media ?? transcript)?.deletingPathExtension().lastPathComponent ?? ""
    }
}

struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var data: Data
    var format: ExportFormat

    init(data: Data, format: ExportFormat) {
        self.data = data
        self.format = format
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        format = .txt
    }

    var contentType: UTType { UTType(filenameExtension: format.fileExtension) ?? .data }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct AppCommands: Commands {
    let app: AppState
    @FocusedValue(\.editor) private var editor

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nova transcrição") { app.importing = true }
                .keyboardShortcut("n")
            Button("Voltar para a lista") {
                editor?.saveNow()
                if !app.path.isEmpty { app.path.removeLast() }
            }
            .keyboardShortcut("w")
            .disabled(editor == nil)
        }

        CommandGroup(replacing: .importExport) {
            Button("Exportar para Word") { editor?.export(.docx) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(editor == nil)
            Button("Editar como texto") { editor?.showRawEditor = true }
                .disabled(editor == nil)
            Button("Informações") { editor?.showInfo = true }
                .keyboardShortcut("i")
                .disabled(editor == nil)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Buscar e substituir") { editor?.openFind() }
                .keyboardShortcut("f")
                .disabled(editor == nil)
            Button("Próxima ocorrência") { editor?.findNext() }
                .keyboardShortcut("g")
                .disabled(editor == nil)
        }

        CommandMenu("Áudio") {
            Button("Tocar ou pausar") { editor?.perform(.toggle) }
                .keyboardShortcut(.return, modifiers: .command)
            Button("Voltar") { editor?.perform(.back) }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Button("Avançar") { editor?.perform(.forward) }
                .keyboardShortcut(.downArrow, modifiers: .command)
            Divider()
            Button("Mais devagar") { editor?.player.slower() }
                .keyboardShortcut("-")
            Button("Mais rápido") { editor?.player.faster() }
                .keyboardShortcut("=")
        }

        CommandMenu("Trecho") {
            Button("Trecho de cima") { editor?.perform(.previous) }
                .keyboardShortcut(.upArrow, modifiers: .option)
            Button("Trecho de baixo") { editor?.perform(.next) }
                .keyboardShortcut(.downArrow, modifiers: .option)
            Button("Ir para o que está tocando") { editor?.goToActive() }
                .keyboardShortcut("j")
            Button("Marcar como revisado") { editor?.markReviewed() }
                .keyboardShortcut("d")
            Divider()
            Button(editor?.project.speakers.first ?? "Falante 1") { editor?.setSpeaker(0) }
                .keyboardShortcut("1")
            Button(editor?.project.speakers.dropFirst().first ?? "Falante 2") { editor?.setSpeaker(1) }
                .keyboardShortcut("2")
            Button(editor.flatMap { $0.project.speakers.count > 2 ? $0.project.speakers[2] : nil } ?? "Falante 3") {
                editor?.setSpeaker(2)
            }
            .keyboardShortcut("3")
        }

        CommandGroup(replacing: .appSettings) {
            Button("Ajustes") { app.showSettings = true }
                .keyboardShortcut(",")
        }

        CommandGroup(replacing: .help) {
            Button("Atalhos de teclado") { app.showShortcuts = true }
                .keyboardShortcut("/")
        }
    }
}
