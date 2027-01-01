import SwiftUI

struct Highlight: Equatable, Sendable {
    let text: String
    let title: String?
    let url: String?
    var explanation: Explanation?
    var translation: String?

    init(text: String, origin: ReadingOrigin = .init(), explanation: Explanation? = nil, translation: String? = nil) {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = origin.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.url = origin.identity.flatMap(ReadingSource.webIdentity)
        self.explanation = explanation
        self.translation = translation
    }

    var sections: [ReadingSection] {
        var result = [ReadingSection(heading: "Original text", paragraphs: [text])]
        if let explanation {
            let paragraphs = [explanation.meaning, explanation.example, explanation.takeaway, explanation.purpose ?? ""]
            result.append(ReadingSection(heading: "Saved explanation", paragraphs: paragraphs.filter { !$0.isEmpty }))
        }
        if let translation {
            result.append(ReadingSection(heading: "Saved translation", paragraphs: [translation]))
        }
        return result
    }
}

extension ReadingLibrary {
    // Highlights have independent identities, even when the page is already an article.
    @discardableResult
    func saveHighlight(_ highlight: Highlight) throws -> ReadingSource {
        guard !PassageText.normalize(highlight.text).isEmpty else { throw LibraryError.empty }
        let sections = highlight.sections
        let fallback = highlight.text.split(whereSeparator: \.isWhitespace).prefix(14).joined(separator: " ")
        let title = [highlight.title, String(fallback.prefix(90))].compactMap { $0 }.first { !$0.isEmpty } ?? "Highlight"
        let duplicates = try db.rows("""
            SELECT source.identity FROM source JOIN section s ON s.source=source.id
            JOIN passage p ON p.section=s.id WHERE source.kind='highlight' AND p.position=0
            AND p.original=? AND source.highlightURL=? AND source.title=?
            """, [highlight.text, highlight.url ?? "", title])
        for row in duplicates {
            if let saved = try source(identity: row[0]),
               try highlightSections(saved) == sections { return saved }
        }
        return try save(ReadingDocument(kind: .highlight, identity: "highlight:" + UUID().uuidString,
            title: title, sections: sections, highlightURL: highlight.url))
    }

    func highlightSections(_ source: ReadingSource) throws -> [ReadingSection] {
        let rows = try db.rows("""
            SELECT heading,original FROM section JOIN passage ON passage.section=section.id
            WHERE section.source=? ORDER BY position
            """, [source.id])
        var sections: [ReadingSection] = []
        for row in rows {
            if sections.last?.heading != row[0] { sections.append(.init(heading: row[0], paragraphs: [])) }
            sections[sections.count - 1].paragraphs.append(row[1])
        }
        return sections
    }
}

struct SaveHighlightButton: View {
    let highlight: Highlight
    @State private var saved: Highlight?
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        Button {
            saving = true
            Task {
                defer { saving = false }
                do {
                    try await ReadingLibrary.shared.saveHighlight(highlight)
                    NotificationCenter.default.post(name: LibraryWindow.changed, object: nil)
                    saved = highlight
                } catch { self.error = error.localizedDescription }
            }
        } label: {
            Label(saved == highlight ? "Saved" : "Save to Library",
                  systemImage: saved == highlight ? "bookmark.fill" : "bookmark")
        }
        .foregroundStyle(Color.jade)
        .disabled(saving)
        .help("Save the selection and its result on this Mac as a highlight.")
        .onReceive(NotificationCenter.default.publisher(for: LibraryWindow.changed)) { _ in saved = nil }
        .alert("Couldn’t save highlight", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }
}

struct HighlightView: View {
    let source: ReadingSource
    @Environment(\.dismiss) private var dismiss
    @State private var sections: [ReadingSection] = []
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(verbatim: source.title).font(.headline).lineLimit(2)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack {
                Text(source.date, style: .date)
                if let url = source.link { Link("Open original ↗", destination: url) }
            }
            if let failure { Text(failure).foregroundStyle(Color.rust) }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sections, id: \.heading) { section in
                        Text(section.heading).font(.headline).foregroundStyle(Color.jade)
                        Text(verbatim: section.paragraphs.joined(separator: "\n\n")).textSelection(.enabled)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20).frame(width: 470, height: 380).background(Color.canvas)
        .task {
            do { sections = try await ReadingLibrary.shared.highlightSections(source) }
            catch { failure = error.localizedDescription }
        }
    }
}
