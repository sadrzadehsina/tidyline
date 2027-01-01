import SwiftUI

@MainActor
enum KnowledgeWindow {
    private static let window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: KnowledgeView()))
        window.title = "Personal Knowledge Search"
        window.setContentSize(NSSize(width: 660, height: 600))
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }()

    static func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

struct KnowledgeView: View {
    @State private var query = KnowledgeQuery()
    @State private var hits: [KnowledgeHit] = []
    @State private var answer: KnowledgeAnswer?
    @State private var work: Task<Void, Never>?
    @State private var searching = false
    @State private var failure: String?
    @State private var focusedHit: Int?
    @FocusState private var typing: Bool
    private let library = ReadingLibrary.shared

    init() {}

    #if DEBUG
    init(question: String, hits: [KnowledgeHit], answer: KnowledgeAnswer) {
        _query = State(initialValue: KnowledgeQuery(question: question))
        _hits = State(initialValue: hits)
        _answer = State(initialValue: answer)
    }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                    TextField("Ask a question or search saved text…", text: $query.question)
                        .textFieldStyle(.plain).font(.system(size: 16)).focused($typing)
                        .onSubmit { if !query.trimmed.isEmpty { run(ask: true) } }
                    if !query.question.isEmpty {
                        Button { query.question = ""; typing = true } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted)
                        }.accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 12).frame(height: 40)
                .background(Color.paper, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.hairline))
                if work != nil && !searching {
                    Button("Cancel") { cancel() }.buttonStyle(MainAction())
                } else {
                    Button("Ask") { run(ask: true) }.buttonStyle(MainAction()).disabled(query.trimmed.isEmpty)
                }
            }
            HStack {
                Picker("Sources", selection: $query.scope) {
                    ForEach(KnowledgeQuery.Scope.allCases, id: \.self) { Text($0.rawValue) }
                }.labelsHidden().fixedSize()
                Picker("Saved", selection: $query.period) {
                    ForEach(KnowledgeQuery.Period.allCases, id: \.self) { Text($0.rawValue) }
                }.fixedSize()
                Spacer()
                Button { LibraryWindow.show() } label: { Label("Reading Library", systemImage: "books.vertical") }
                    .foregroundStyle(Color.jade)
            }.buttonStyle(.automatic)
            if let failure { Text(failure).foregroundStyle(Color.rust).fixedSize(horizontal: false, vertical: true) }
            Paper {
                if query.trimmed.isEmpty {
                    ContentUnavailableView("Search your library", systemImage: "text.magnifyingglass",
                        description: Text("Try “What did I save last week about AI agents?”\nSearch includes enabled articles, highlights and books with Use entire book turned on."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if hits.isEmpty && work == nil && failure == nil {
                    ContentUnavailableView("No matching passages", systemImage: "magnifyingglass",
                        description: Text("Try a keyword from your sources or change the filters. For books, enable Use entire book in Reading Library."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    results
                }
            }
            Text("Search stays on this Mac. Ask sends your question and matching excerpts to Codex.")
                .font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(20).frame(minWidth: 540, minHeight: 420)
        .foregroundStyle(Color.ink).background(Color.canvas).tint(Color.jade).buttonStyle(.plain)
        .onAppear { typing = true }
        .onChange(of: query) { run(ask: false) }
        .onReceive(NotificationCenter.default.publisher(for: LibraryWindow.changed)) { _ in run(ask: false) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { event in
            guard let window = event.object as? NSWindow, window.title == "Personal Knowledge Search" else { return }
            cancel()
            query = KnowledgeQuery()
            answer = nil
            hits = []
            failure = nil
        }
        .onExitCommand { if work != nil { cancel() } else { NSApp.keyWindow?.performClose(nil) } }
    }

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if work != nil {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text(searching ? "Searching on this Mac…" : "Answering from your library…")
                        }.foregroundStyle(Color.muted)
                    }
                    if let answer {
                        Text("Answer").font(.headline).foregroundStyle(Color.jade)
                        if answer.points.isEmpty {
                            Text("The matching passages don’t give enough information to answer this.")
                        }
                        ForEach(Array(answer.points.enumerated()), id: \.offset) { _, point in
                            VStack(alignment: .leading, spacing: 7) {
                                Text(verbatim: point.text).font(.system(size: 16)).lineSpacing(3).textSelection(.enabled)
                                HStack {
                                    ForEach(hits.filter { point.citations.contains($0.id) }) { hit in
                                        Button {
                                            focusedHit = hit.id
                                            withAnimation { proxy.scrollTo(hit.id, anchor: .top) }
                                        } label: {
                                            Text("[\(hit.id)]").fontWeight(.semibold).foregroundStyle(Color.jade)
                                        }.help(hit.source.title).accessibilityLabel("Show source \(hit.id), \(hit.source.title)")
                                    }
                                }
                            }
                        }
                        Rule()
                    }
                    if !hits.isEmpty {
                        Text("Matching excerpts · \(query.effectivePeriod.rawValue)").font(.headline)
                        ForEach(hits) { hit in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(verbatim: "[\(hit.id)]  " + hit.source.title).fontWeight(.semibold).lineLimit(2)
                                    Spacer()
                                    if let link = hit.source.link { Link("Open ↗", destination: link).foregroundStyle(Color.jade) }
                                }
                                Text(verbatim: [hit.source.kind.rawValue.capitalized, hit.source.date.formatted(date: .abbreviated, time: .omitted), hit.location].joined(separator: " · "))
                                    .font(.callout).foregroundStyle(Color.muted)
                                Text(verbatim: hit.text).lineSpacing(3).textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            .background(focusedHit == hit.id ? Color.mint : Color.canvas, in: RoundedRectangle(cornerRadius: 12))
                            .id(hit.id)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func cancel() {
        work?.cancel()
        work = nil
        searching = false
    }

    private func run(ask: Bool) {
        cancel()
        failure = nil
        answer = nil
        hits = []
        focusedHit = nil
        guard !query.trimmed.isEmpty else { return }
        searching = true
        work = Task { [query] in
            defer { if !Task.isCancelled { work = nil; searching = false } }
            do {
                if !ask { try await Task.sleep(for: .milliseconds(200)) }
                let matches = try await library.search(query)
                try Task.checkCancellation()
                hits = matches
                searching = false
                if ask && !matches.isEmpty {
                    let result = try await library.ask(query, using: matches)
                    try Task.checkCancellation()
                    answer = result
                }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}
