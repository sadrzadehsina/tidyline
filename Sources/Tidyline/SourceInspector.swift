import SwiftUI

struct SourceInspector: View {
    @Bindable var session: ReadingSession
    @State private var sources: [ReadingSource] = []
    @State private var error: String?
    @State private var attaching = false
    @State private var nearby = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(state).font(.headline)
                Spacer()
                Button("Reading Library…") {
                    session.inspecting = false
                    LibraryWindow.show()
                }
            }
            if session.stale {
                Text("This passage wasn’t found in the saved copy. Refresh the source or choose another.")
                    .foregroundStyle(Color.rust).fixedSize(horizontal: false, vertical: true)
            }
            if let error { Text(error).foregroundStyle(Color.rust) }
            if attaching {
                Text("Paste nearby text for this session. Include only what you want sent to Codex.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $nearby).frame(height: 130)
                HStack {
                    Button("Cancel") { attaching = false }
                    Spacer()
                    Button("Use nearby text") { session.regenerate(nearby: nearby) }
                        .disabled(PassageText.normalize(nearby).isEmpty)
                }
            } else if !session.matches.isEmpty || session.displayedContext != nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !session.matches.isEmpty && (session.matches.count > 1 || session.displayedSupport == nil) {
                            Text("Choose a passage").font(.headline)
                            ForEach(session.matches) { match in
                                Button { session.start(match: match) } label: {
                                    VStack(alignment: .leading) {
                                        Text(verbatim: match.source.title)
                                        Text(verbatim: match.label).font(.caption)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }.buttonStyle(.bordered)
                            }
                        }
                        if let context = session.displayedContext {
                            if context.spoilerFree { Label("Only earlier text", systemImage: "lock") }
                            ForEach(Array(context.excerpts.enumerated()), id: \.offset) { _, excerpt in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(verbatim: excerpt.location).font(.caption.bold()).foregroundStyle(Color.jade)
                                    Text(verbatim: excerpt.text).textSelection(.enabled).fontWeight(.regular)
                                }
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 205)
            }
            HStack {
                Menu("Change source") {
                    Button("Paste Nearby Text…") { attaching = true }
                    Divider()
                    ForEach(sources) { source in
                        Button(source.title) { session.start(chosen: source) }
                    }
                }
                Button("Use selection only") { session.regenerate() }.buttonStyle(.bordered)
            }
        }
        .padding(16).frame(width: 365).buttonStyle(.automatic)
        .task {
            do { sources = try await ReadingLibrary.shared.sources().filter { $0.enabled && $0.kind != .highlight } }
            catch { self.error = error.localizedDescription }
        }
    }

    private var state: String {
        guard let support = session.displayedSupport else { return session.displayedContext == nil ? "Selection only" : "Nearby text" }
        if support.nearby { return "Nearby text" }
        return support.match.source.isBook ? "Book context" : "Article context"
    }
}
