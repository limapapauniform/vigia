import SwiftUI

/// Usado só nas capturas de tela automáticas do CI.
@MainActor enum LaunchOptions {
    static var openFirst = ProcessInfo.processInfo.arguments.contains("-abrir")
    static let showFind = ProcessInfo.processInfo.arguments.contains("-buscar")
    static var showSettings = ProcessInfo.processInfo.arguments.contains("-ajustes")
    static var showShortcuts = ProcessInfo.processInfo.arguments.contains("-atalhos")
    static var showNew = ProcessInfo.processInfo.arguments.contains("-novo")
    static let openVideo = ProcessInfo.processInfo.arguments.contains("-video")
    static let edit = ProcessInfo.processInfo.arguments.contains("-editar")
    static var showInfo = ProcessInfo.processInfo.arguments.contains("-info")
    static let monitor = ProcessInfo.processInfo.arguments.contains("-monitor")
    static var showRaw = ProcessInfo.processInfo.arguments.contains("-texto")
    static var sample = ProcessInfo.processInfo.arguments.contains("-teste")
}

struct LibraryView: View {
    @Environment(Store.self) private var store
    @Environment(AppState.self) private var app
    @State private var selection: UUID?
    @State private var pendingDelete: Project?
    @FocusState private var listFocused: Bool
    @Environment(\.colors) private var colors

    var body: some View {
        @Bindable var app = app
        NavigationStack(path: $app.path) {
            VStack(spacing: 0) {
                header
                content
            }
                .background(AppBackground().ignoresSafeArea())
                .navigationTitle("Transcrições")
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: UUID.self) { id in
                    if let project = store.project(id) {
                        EditorScreen(project: project)
                    }
                }
        }
        .fileImporter(isPresented: $app.importing, allowedContentTypes: Importing.all,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result, !urls.isEmpty {
                app.draft = Draft(urls: urls)
            }
        }
        .sheet(item: $app.draft) { draft in
            NewProjectSheet(draft: draft)
        }
        .sheet(isPresented: $app.showShortcuts) {
            ShortcutsView()
        }
        .sheet(isPresented: $app.showSettings) {
            SettingsView()
        }
        .alert("Apagar “\(pendingDelete?.name ?? "")”?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("Apagar", role: .destructive) {
                if let p = pendingDelete { delete(p) }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .onAppear {
            if LaunchOptions.sample, store.projects.isEmpty {
                LaunchOptions.sample = false
                Task { if let p = try? await store.createSample() { app.path = [p.id] } }
            }
            if LaunchOptions.showSettings { LaunchOptions.showSettings = false; app.showSettings = true }
            if LaunchOptions.showShortcuts { LaunchOptions.showShortcuts = false; app.showShortcuts = true }
            if LaunchOptions.showNew { LaunchOptions.showNew = false; app.draft = Draft(urls: []) }
        }
    }

    /// Título e botões na mesma linha, um pouco abaixo da barra de status.
    private var header: some View {
        HStack(alignment: .center) {
            Text("Transcrições")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Theme.text)
            Spacer()
            HStack(spacing: 4) {
                Button { app.showSettings = true } label: { TopIcon(symbol: "gearshape", size: 21) }
                    .accessibilityLabel("Ajustes")
                Button { app.importing = true } label: { TopIcon(symbol: "plus", size: 21) }
                    .accessibilityLabel("Nova transcrição")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 2)
            .appGlass(in: .capsule)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var content: some View {
        if store.projects.isEmpty {
            VStack(spacing: 0) {
                Image(systemName: "waveform")
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.bottom, 20)
                Text("Nenhuma transcrição")
                    .font(.system(size: 22, weight: .semibold))
                    .padding(.bottom, 28)
                Button { app.importing = true } label: {
                    Label("Nova transcrição", systemImage: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        .padding(.horizontal, 8)
                }
                .modifier(ProminentGlass(color: colors.button, neutral: colors.buttonIsNeutral))
                .controlSize(.large)
                .padding(.bottom, 14)
                Button {
                    Task { if let p = try? await store.createSample() { app.path = [p.id] } }
                } label: {
                    Label("Transcrição de teste", systemImage: "plus")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 60)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.projects) { project in
                            ProjectRow(project: project, selected: project.id == selection)
                                .id(project.id)
                                .onTapGesture { open(project) }
                                .contextMenu {
                                    Button("Apagar", systemImage: "trash", role: .destructive) {
                                        pendingDelete = project
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .onChange(of: selection) { _, id in
                    if let id { withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo(id) } }
                }
            }
            .focusable()
            .focused($listFocused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(1); return .handled }
            .onKeyPress(.upArrow) { move(-1); return .handled }
            .onKeyPress(.return) {
                if let id = selection, let p = store.project(id) { open(p) }
                return .handled
            }
            .onKeyPress(.delete, phases: .down) { press in
                guard press.modifiers.contains(.command), let id = selection, let p = store.project(id) else {
                    return .ignored
                }
                pendingDelete = p
                return .handled
            }
            .onAppear {
                if selection == nil || store.project(selection!) == nil { selection = store.projects.first?.id }
                listFocused = true
                if LaunchOptions.openFirst,
                   let first = LaunchOptions.openVideo
                    ? store.projects.first(where: { $0.kind == .video })
                    : store.projects.first(where: { $0.kind == .audio }) {
                    LaunchOptions.openFirst = false
                    app.path = [first.id]
                }
            }
        }
    }

    private func move(_ delta: Int) {
        let ids = store.projects.map(\.id)
        guard !ids.isEmpty else { return }
        let current = selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        selection = ids[min(max(current + delta, 0), ids.count - 1)]
    }

    private func open(_ p: Project) {
        selection = p.id
        app.path = [p.id]
    }

    private func delete(_ p: Project) {
        let ids = store.projects.map(\.id)
        let i = ids.firstIndex(of: p.id) ?? 0
        store.delete(p)
        let remaining = store.projects.map(\.id)
        selection = remaining.isEmpty ? nil : remaining[min(i, remaining.count - 1)]
        pendingDelete = nil
    }
}

struct ProjectRow: View {
    let project: Project
    let selected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: project.kind == .video ? "film" : "waveform")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(timecode(project.duration))
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            ProgressBadge(value: project.progress)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 64)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Theme.highlight : .clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ProgressBadge: View {
    let value: Double
    @Environment(\.colors) private var colors

    var body: some View {
        if value >= 1 {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(colors.toggle)
        } else {
            Text("\(Int(value * 100))%")
                .font(.system(size: 14, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.secondary)
        }
    }
}

struct NewProjectSheet: View {
    @Environment(Store.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var draft: Draft
    @State private var picking = false
    @State private var pickingTranscript = false
    @State private var working = false
    @State private var error: String?
    @FocusState private var nameFocused: Bool
    @Environment(\.colors) private var colors

    var body: some View {
        Sheet(title: "Nova transcrição", close: { dismiss() }, confirm: create,
              confirmDisabled: !canCreate, busy: working) {
            Card {
                CardRow {
                    TextField("Entrevistado", text: $draft.name)
                        .focused($nameFocused)
                        .onSubmit(create)
                }
            }
            Card {
                fileRow("Mídia", icon: "waveform", url: draft.media) {
                    pickingTranscript = false
                    picking = true
                }
                .keyboardShortcut("m")
                CardDivider()
                fileRow("Transcrição", icon: "text.alignleft", url: draft.transcript) {
                    pickingTranscript = true
                    picking = true
                }
                .keyboardShortcut("t")
            }
            if let error {
                Text(error)
                    .font(.system(size: 14))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 18)
            }
        }
        .fileImporter(isPresented: $picking,
                      allowedContentTypes: pickingTranscript ? Importing.transcripts : Importing.media) { result in
            guard case .success(let url) = result else { return }
            if pickingTranscript {
                draft.transcript = url
            } else {
                draft.media = url
                if draft.name.isEmpty { draft.name = url.deletingPathExtension().lastPathComponent }
            }
            error = nil
        }
        .onAppear { nameFocused = true }
        .interactiveDismissDisabled(working)
    }

    private var canCreate: Bool {
        draft.media != nil && !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && !working
    }

    private func fileRow(_ title: String, icon: String, url: URL?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CardRow {
                Image(systemName: icon)
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 22)
                Text(title)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 16)
                Text(url?.lastPathComponent ?? "Escolher")
                    .foregroundStyle(url == nil ? Theme.tertiary : Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .buttonStyle(.plain)
    }

    private func create() {
        guard canCreate, let media = draft.media else { return }
        working = true
        error = nil
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        let transcript = draft.transcript
        Task {
            do {
                let p = try await store.create(name: name, media: media, transcript: transcript)
                dismiss()
                app.path = [p.id]
            } catch {
                self.error = error.localizedDescription
                working = false
            }
        }
    }
}

