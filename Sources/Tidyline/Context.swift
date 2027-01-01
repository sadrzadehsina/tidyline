import Foundation

enum PassageText {
    private static let words = try! NSRegularExpression(pattern: #"[\p{L}\p{N}\p{M}]+"#)

    static func joinedLines(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00ad}", with: "")
            .replacingOccurrences(of: #"(?<=\p{L})[-‐]\h*\R\h*(?=\p{L})"#, with: "", options: .regularExpression)
    }

    static func normalize(_ text: String) -> String {
        joinedLines(text).folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    // Only the prefix before the first selected word is safe, even within a paragraph.
    static func prefix(_ original: String, words count: Int) -> String {
        guard count > 0 else { return "" }
        let text = joinedLines(original) as NSString
        let matches = words.matches(in: text as String, range: NSRange(location: 0, length: text.length))
        guard matches.indices.contains(count - 1) else { return "" }
        let prefix = text.substring(to: NSMaxRange(matches[count - 1].range))
        return normalize(prefix).split(separator: " ").count == count ? prefix : ""
    }
}

struct SourceContext: Codable, Equatable, Sendable {
    struct Excerpt: Codable, Equatable, Sendable {
        let location: String
        let text: String
    }
    let title: String
    let heading: String
    let location: String
    let spoilerFree: Bool
    var excerpts: [Excerpt]

    static func nearby(_ text: String, title: String = "Nearby text", spoilerFree: Bool = false) -> SourceContext {
        var budget = ExcerptBudget()
        budget.add(text, at: "Nearby text")
        return SourceContext(title: title, heading: "", location: "Nearby text",
                             spoilerFree: spoilerFree, excerpts: budget.excerpts)
    }
}

// IDs, file paths and URLs stay local.
struct PassageMatch: Identifiable, Equatable, Sendable {
    let source: ReadingSource
    let position: Int
    let end: Int
    let word: Int
    let heading: String
    let location: String
    var id: String { "\(source.id):\(position):\(word)" }
    var label: String { [heading, location].filter { !$0.isEmpty }.joined(separator: " · ") }
}

struct ReadingOrigin: Sendable {
    var identity: String?
    var nearby: String?
    var title: String?
}

struct ReadingSupport: Sendable {
    let match: PassageMatch
    var context: SourceContext
    var nearby = false
}

struct Lookup: Sendable {
    var support: ReadingSupport?
    var matches: [PassageMatch] = []
    var stale = false
}

private struct Paragraph {
    let position: Int
    let text: String
    let normalized: String
    let heading: String
    let location: String
    let section: String
    var label: String { [heading, location].filter { !$0.isEmpty }.joined(separator: " · ") }

    init(_ row: [String]) {
        position = Int(row[0]) ?? 0
        text = row[1]
        normalized = row[2]
        heading = row[3]
        location = [row[4], "¶ \(position + 1)"].filter { !$0.isEmpty }.joined(separator: " · ")
        section = row[5]
    }
}

private struct ExcerptBudget {
    var remaining = 1500
    var perExcerpt = 1500
    var seen = Set<String>()
    var excerpts: [SourceContext.Excerpt] = []

    mutating func add(_ text: String, at location: String, tail: Bool = false) {
        guard remaining > 0 else { return }
        let key = PassageText.normalize(text)
        guard !key.isEmpty, seen.insert(key).inserted else { return }
        let words = text.split(whereSeparator: \.isWhitespace)
        let count = min(perExcerpt, remaining)
        let clipped = words.count <= count ? text :
            (tail ? "…" + words.suffix(count).joined(separator: " ") : words.prefix(count).joined(separator: " ") + "…")
        excerpts.append(.init(location: location, text: clipped))
        remaining -= min(count, words.count)
    }
}

extension ReadingLibrary {
    private static let paragraphs = """
        SELECT p.position,p.original,p.normalized,s.heading,s.location,s.id
        FROM passage p JOIN section s ON s.id=p.section
        """

    func lookup(_ passage: String, origin: ReadingOrigin = .init(), chosen: ReadingSource? = nil) throws -> Lookup {
        let needle = PassageText.normalize(passage)
        guard !needle.isEmpty else { return Lookup() }
        var result = Lookup()
        let candidates: [ReadingSource]
        if let chosen {
            try validate(chosen)
            candidates = [chosen]
        } else if let identity = origin.identity {
            guard let source = try source(identity: identity), source.enabled else { return result }
            candidates = [source]
        } else {
            // Search a single anchor token so a quote can span arbitrarily many paragraphs.
            guard let anchor = needle.split(separator: " ").map(String.init).max(by: { $0.count < $1.count }) else { return result }
            let ids = try db.rows("""
                SELECT DISTINCT s.source FROM search JOIN passage p ON search.rowid=p.id
                JOIN section s ON s.id=p.section WHERE search MATCH ?
                """, ["\"\(anchor)\""]).map { $0[0] }
            candidates = try sources().filter { $0.enabled && $0.kind != .highlight && ids.contains($0.id) }
        }
        for source in candidates {
            try Task.checkCancellation()
            let rows = try db.rows(Self.paragraphs + " WHERE s.source=? ORDER BY p.position", [source.id]).map(Paragraph.init)
            let joined = NSMutableString(capacity: 0)
            var offsets: [Int] = []
            for row in rows {
                offsets.append(joined.length)
                joined.append(" " + row.normalized)
            }
            joined.append(" ")
            let query = " " + needle + " "
            var cursor = 0, first = 0
            while cursor < joined.length {
                try Task.checkCancellation()
                let range = joined.range(of: query, options: .literal, range: NSRange(location: cursor, length: joined.length - cursor))
                guard range.location != NSNotFound else { break }
                while first + 1 < offsets.count && offsets[first + 1] <= range.location { first += 1 }
                var last = first
                while last + 1 < offsets.count && offsets[last + 1] < NSMaxRange(range) - 1 { last += 1 }
                let row = rows[first]
                let before = joined.substring(with: NSRange(location: offsets[first], length: range.location - offsets[first]))
                let word = before.split(separator: " ").count
                let location = row.location + (word == 0 ? "" : " · word \(word + 1)")
                result.matches.append(PassageMatch(source: source, position: first, end: last, word: word,
                                                   heading: row.heading, location: location))
                cursor = range.location + 1 // include overlapping occurrences
                if result.matches.count >= 100 { return result }
            }
        }
        guard chosen != nil || origin.identity != nil, let source = candidates.first else { return result }
        if result.matches.count == 1, let match = result.matches.first {
            result.support = try support(match, passage: passage)
        } else if result.matches.isEmpty {
            result.stale = true
            if let nearby = origin.nearby {
                let match = PassageMatch(source: source, position: 0, end: 0, word: 0, heading: "", location: "Nearby text")
                let context = SourceContext.nearby(nearby, title: source.title,
                                                   spoilerFree: source.isBook && !source.entireBook)
                result.support = ReadingSupport(match: match, context: context, nearby: true)
            }
        }
        return result
    }

    func validate(_ saved: ReadingSource) throws {
        guard saved.enabled, try source(identity: saved.identity) == saved else { throw LibraryError.changed }
    }

    func support(_ match: PassageMatch, passage: String, question: String? = nil,
                 original: SourceContext? = nil) throws -> ReadingSupport {
        let source = match.source
        try validate(source)
        let limited = source.isBook && !source.entireBook
        var budget = ExcerptBudget()
        budget.seen.insert(PassageText.normalize(passage))
        let nearby = try db.rows(Self.paragraphs + " WHERE s.source=? AND p.position BETWEEN ? AND ? ORDER BY p.position",
                                 [source.id, String(max(0, match.position - 2)), String(limited ? match.position : match.end + 1)])
            .map(Paragraph.init)
        guard let current = nearby.first(where: { $0.position == match.position }) else { throw LibraryError.changed }
        func add(_ row: Paragraph) {
            let text = limited && row.position == match.position ? PassageText.prefix(row.text, words: match.word) : row.text
            budget.add(text, at: row.label,
                       tail: row.position <= match.position)
        }
        if let original {
            for excerpt in original.excerpts { budget.add(excerpt.text, at: excerpt.location) }
        } else if !source.isBook {
            let all = try db.rows(Self.paragraphs + " WHERE s.source=? ORDER BY p.position", [source.id]).map(Paragraph.init)
            if all.reduce(0, { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }) <= budget.remaining {
                all.forEach(add)
            }
        }
        if original == nil && budget.excerpts.isEmpty {
            // Reserve room for earlier definitions and question-specific excerpts, even with long PDF paragraphs.
            budget.remaining = 1200
            budget.perExcerpt = 220
            nearby.filter { $0.position <= match.position || $0.position >= match.end }.forEach(add)
        }
        let stop: Set<String> = ["the", "and", "for", "are", "this", "that", "what", "how", "does",
                                 "was", "have", "with", "from", "they", "why", "can", "you"]
        let terms = PassageText.normalize(question ?? passage).split(separator: " ").map(String.init)
            .filter { $0.count > 2 && !stop.contains($0) }.prefix(32)
        if !terms.isEmpty, budget.remaining > 0 {
            let query = terms.map { "\"\($0)\"" }.joined(separator: " OR ")
            let rows = try db.rows(Self.paragraphs + """
                 JOIN search ON search.rowid=p.id
                 WHERE s.source=? AND search MATCH ? AND p.position < ?
                 ORDER BY (p.normalized LIKE '% means %' OR p.normalized LIKE '% defined as %'
                           OR p.normalized LIKE '% refers to %' OR p.normalized LIKE '% is a %') DESC,
                          (s.id=?) DESC, rank LIMIT 12
                """, [source.id, query, String(limited ? match.position : Int.max), current.section])
            let limit = budget.excerpts.count + 3
            budget.perExcerpt = 200
            let existing = Set(budget.excerpts.map(\.location))
            for row in rows where budget.excerpts.count < limit {
                let paragraph = Paragraph(row)
                if !existing.contains(paragraph.label) { add(paragraph) }
            }
        }
        return ReadingSupport(match: match, context: SourceContext(title: source.title, heading: match.heading,
            location: match.location, spoilerFree: limited, excerpts: budget.excerpts))
    }
}
