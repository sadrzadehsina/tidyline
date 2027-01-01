import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum LibraryWindow {
    static let changed = Notification.Name("ReadingLibraryChanged")
    private static let window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: LibraryView()))
        window.title = "Reading Library"
        window.setContentSize(NSSize(width: 580, height: 570))
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }()

    static func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: changed, object: nil)
    }
}

private struct LibraryView: View {
    @State private var sources: [ReadingSource] = []
    @State private var selected: String?
    @State private var search = ""
    @State private var error: String?
    @State private var paste = false
    @State private var editing: ReadingSource?
    @State private var title = ""
    @State private var author = ""
    @State private var content = ""
    @State private var clearing = false
    @State private var removing: ReadingSource?
    @State private var viewing: ReadingSource?
    @State private var work: Task<Void, Never>?
    private let library = ReadingLibrary.shared

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                TextField("Filter titles and authors…", text: $search)
                    .textFieldStyle(.roundedBorder)
                Button("Ask Library…") { KnowledgeWindow.show() }
                Menu {
                    Button("Paste Article…") { edit(nil) }
                    Button("PDF or EPUB…") { chooseBook() }
                } label: { Label("Import", systemImage: "plus") }.fixedSize().disabled(work != nil)
            }
            List(selection: $selected) {
                group("Highlights", kinds: [.highlight])
                group("Articles", kinds: [.article])
                group("Books", kinds: [.pdf, .epub])
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                if sources.isEmpty {
                    ContentUnavailableView("No saved sources", systemImage: "books.vertical",
                        description: Text("Save a highlight from Explain or Translate, paste an article or import a book."))
                }
            }
            if let source = sources.first(where: { $0.id == selected }) {
                VStack(alignment: .leading, spacing: 10) {
                    if source.web || source.isBook {
                        Text(verbatim: source.identity).lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Toggle(source.kind == .highlight ? "Include in Personal Knowledge Search" : "Use as context",
                           isOn: preference(source, entire: false))
                    if source.isBook {
                        Toggle("Use entire book (may reveal spoilers)", isOn: preference(source, entire: true))
                    }
                    HStack {
                        if source.kind == .highlight {
                            Button("View highlight…") { viewing = source }
                        } else {
                            Button("Refresh…") { refresh(source) }
                        }
                        Spacer()
                        Button("Remove…", role: .destructive) { removing = source }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if let error { Text(error).foregroundStyle(Color.rust).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button("Clear Reading Library…") { clearing = true }.disabled(sources.isEmpty)
                Spacer()
                if work != nil {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { work?.cancel() }
                }
            }
        }
        .padding(18).frame(minWidth: 500, minHeight: 440)
        .background(Color.canvas).tint(Color.jade)
        .task { await load() }
        .sheet(item: $viewing) { HighlightView(source: $0) }
        .onReceive(NotificationCenter.default.publisher(for: LibraryWindow.changed)) { _ in
            Task { await load() }
        }
        .sheet(isPresented: $paste, onDismiss: {
            title = ""
            author = ""
            content = ""
            editing = nil
        }) { pasteSheet }
        .alert("Clear Reading Library?", isPresented: $clearing) {
            Button("Clear", role: .destructive) { run { try await library.clear() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This deletes all extracted text and reading preferences. Original files stay in place.") }
        .alert("Remove this source?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { source in
            Button("Remove", role: .destructive) { run { try await library.remove(source) } }
            Button("Cancel", role: .cancel) {}
        } message: { source in Text(verbatim: source.title) }
    }

    private func group(_ name: String, kinds: [ReadingSource.Kind]) -> some View {
        let filtered = sources.filter {
            kinds.contains($0.kind) && (search.isEmpty || [$0.title, $0.author, $0.highlightURL ?? $0.identity]
                .joined(separator: " ").localizedCaseInsensitiveContains(search))
        }
        return Section(name) {
            ForEach(filtered) { source in
                HStack {
                    VStack(alignment: .leading) {
                        Text(verbatim: source.title).lineLimit(1)
                        if !source.author.isEmpty { Text(verbatim: source.author).font(.caption).lineLimit(1) }
                    }
                    Spacer()
                    if !source.enabled { Text("Off").foregroundStyle(.secondary) }
                    if source.isBook { Text(source.kind.rawValue.uppercased()) }
                    else { Text(source.date, style: .date) }
                }.tag(source.id).padding(.vertical, 4)
            }
        }
    }

    private func preference(_ source: ReadingSource, entire: Bool) -> Binding<Bool> {
        Binding(get: { entire ? source.entireBook : source.enabled }, set: { value in
            run { try await library.configure(source, enabled: entire ? source.enabled : value,
                                              entireBook: entire ? value : source.entireBook) }
        })
    }

    private func load() async {
        do { sources = try await library.sources() } catch { self.error = error.localizedDescription }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard work == nil else { return }
        error = nil
        work = Task {
            defer { work = nil }
            do {
                try await operation()
                await load()
                NotificationCenter.default.post(name: LibraryWindow.changed, object: nil)
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    private func chooseBook() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .epub]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        run { selected = try await library.importBook(url).id }
    }

    private func refresh(_ source: ReadingSource) {
        if source.web, let url = URL(string: source.identity) {
            error = "Choose Refresh article in the Tidyline extension on this page."
            NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
                                    configuration: NSWorkspace.OpenConfiguration())
        } else if source.isBook, let url = URL(string: source.identity) {
            run { _ = try await library.importBook(url, replacing: source) }
        } else {
            edit(source)
        }
    }

    private func edit(_ source: ReadingSource?) {
        run {
            editing = source
            title = source?.title ?? ""
            author = source?.author ?? ""
            content = if let source { try await library.pastedText(source) } else { "" }
            paste = true
        }
    }

    private var pasteSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save article as context").font(.title2.bold())
            TextField("Title", text: $title)
            TextField("Author (optional)", text: $author)
            TextEditor(text: $content).font(.body).frame(height: 230)
            Text("Saved on this Mac. Explain sends relevant excerpts to Codex.").foregroundStyle(.secondary)
            HStack {
                Button("Cancel") { paste = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    let document = ReadingDocument(identity: editing?.identity ?? "paste:" + UUID().uuidString,
                        title: title, author: author, sections: [.init(paragraphs: content.components(separatedBy: .newlines))])
                    paste = false
                    let prior = editing
                    run { selected = try await library.save(document, replacing: prior).id }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || PassageText.normalize(content).isEmpty)
            }
        }.padding(20).frame(width: 450)
    }
}
