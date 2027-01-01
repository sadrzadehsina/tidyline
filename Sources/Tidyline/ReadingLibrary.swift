import Foundation
import SQLite3

struct ReadingSource: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case article, pdf, epub, highlight }
    let id: String
    let kind: Kind
    let title: String
    let author: String
    let identity: String
    let date: Date
    let enabled: Bool
    let entireBook: Bool
    let revision: String
    var highlightURL: String?
    var isBook: Bool { kind == .pdf || kind == .epub }
    var web: Bool { identity.hasPrefix("http:") || identity.hasPrefix("https:") }
    var link: URL? {
        if let highlightURL, let url = Self.webIdentity(highlightURL) { return URL(string: url) }
        return web || isBook ? URL(string: identity) : nil
    }

    static func webIdentity(_ address: String) -> String? {
        guard var url = URLComponents(string: address),
              let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        url.scheme = scheme
        url.host = host.lowercased()
        if url.path.isEmpty { url.path = "/" }
        url.fragment = nil
        return url.string
    }
}

struct ReadingSection: Codable, Equatable, Sendable {
    var heading: String = ""
    var location: String = ""
    var paragraphs: [String]
}

struct ReadingDocument: Sendable {
    var kind: ReadingSource.Kind = .article
    var identity = "paste:" + UUID().uuidString
    var title: String
    var author = ""
    var sections: [ReadingSection]
    var highlightURL: String?
}

enum LibraryError: LocalizedError {
    case storage, empty, changed, unsupported, oversized
    var errorDescription: String? {
        switch self {
        case .storage: "Couldn’t open or update the Reading Library."
        case .empty: "No readable text found. Use an article or a text-based book."
        case .changed: "This source changed or was removed. Choose the source again or use selection only."
        case .unsupported: "Can’t read this file. Choose an accessible PDF or an unprotected EPUB."
        case .oversized: "This document is too large to import."
        }
    }
}

// One connection, confined to ReadingLibrary's executor.
final class LibraryDatabase {
    private var db: OpaquePointer?

    init(directory: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        // NOFOLLOW also checks parent components such as the /var symlink on macOS.
        guard let parent = realpath(directory.path, nil) else { throw LibraryError.storage }
        defer { free(parent) }
        let path = String(cString: parent) + "/Reading.sqlite"
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK
        else { throw LibraryError.storage }
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        sqlite3_busy_timeout(db, 3000)
        try execute("PRAGMA foreign_keys=ON; PRAGMA secure_delete=ON; PRAGMA temp_store=MEMORY;")
        switch try rows("PRAGMA user_version").first?.first {
        case "0":
            try execute("""
                BEGIN IMMEDIATE;
                CREATE TABLE source(id TEXT PRIMARY KEY, kind TEXT, title TEXT, author TEXT,
                    identity TEXT UNIQUE, imported REAL, revision TEXT);
                CREATE TABLE preference(source TEXT PRIMARY KEY REFERENCES source ON DELETE CASCADE,
                    enabled INTEGER DEFAULT 1, entire INTEGER DEFAULT 0);
                CREATE TABLE section(id INTEGER PRIMARY KEY, source TEXT REFERENCES source ON DELETE CASCADE,
                    ordinal INTEGER, heading TEXT, location TEXT, UNIQUE(source, ordinal));
                CREATE TABLE passage(id INTEGER PRIMARY KEY, section INTEGER REFERENCES section ON DELETE CASCADE,
                    position INTEGER, original TEXT, normalized TEXT, UNIQUE(section, position));
                CREATE VIRTUAL TABLE search USING fts5(normalized);
                CREATE TRIGGER index_passage AFTER INSERT ON passage BEGIN
                    INSERT INTO search(rowid, normalized) VALUES(new.id, new.normalized);
                END;
                CREATE TRIGGER remove_passage AFTER DELETE ON passage BEGIN
                    DELETE FROM search WHERE rowid=old.id;
                END;
                PRAGMA user_version=1;
                COMMIT;
                """)
            fallthrough
        case "1":
            try execute("""
                BEGIN IMMEDIATE;
                ALTER TABLE source ADD COLUMN highlightURL TEXT;
                PRAGMA user_version=2;
                COMMIT;
                """)
        case "2": break
        default: throw LibraryError.storage
        }
        if sqlite3_libversion_number() >= 3_042_000 {
            try execute("INSERT INTO search(search, rank) VALUES('secure-delete', 1);")
        }
    }

    deinit { sqlite3_close(db) }

    func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw LibraryError.storage }
    }

    @discardableResult
    func rows(_ sql: String, _ values: [String] = []) throws -> [[String]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw LibraryError.storage }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            guard !value.contains("\0"),
                  sqlite3_bind_text(statement, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
            else { throw LibraryError.storage }
        }
        var result: [[String]] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE: return result
            case SQLITE_ROW:
                result.append((0..<sqlite3_column_count(statement)).map { String(cString: sqlite3_column_text(statement, $0)) })
            default: throw LibraryError.storage
            }
        }
    }

    var lastID: String { String(sqlite3_last_insert_rowid(db)) }
}

actor ReadingLibrary {
    static let shared = ReadingLibrary(directory: URL.applicationSupportDirectory.appending(path: "Tidyline"))
    private let directory: URL
    private var database: LibraryDatabase?

    init(directory: URL) { self.directory = directory }

    var db: LibraryDatabase {
        get throws {
            if let database { return database }
            let opened = try LibraryDatabase(directory: directory)
            database = opened
            return opened
        }
    }

    func sources() throws -> [ReadingSource] {
        try db.rows("""
            SELECT id,kind,title,author,identity,imported,enabled,entire,revision,COALESCE(highlightURL,'')
            FROM source JOIN preference ON preference.source=source.id ORDER BY imported DESC
            """).map { row in
            guard let kind = ReadingSource.Kind(rawValue: row[1]), let date = Double(row[5]) else { throw LibraryError.storage }
            return ReadingSource(id: row[0], kind: kind, title: row[2], author: row[3], identity: row[4],
                                 date: Date(timeIntervalSince1970: date), enabled: row[6] == "1",
                                 entireBook: row[7] == "1", revision: row[8], highlightURL: row[9].isEmpty ? nil : row[9])
        }
    }

    func source(identity: String) throws -> ReadingSource? {
        try sources().first { $0.identity == identity }
    }

    @discardableResult
    func save(_ document: ReadingDocument, replacing old: ReadingSource? = nil) throws -> ReadingSource {
        try Task.checkCancellation()
        let title = document.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw LibraryError.empty }
        let connection = try db
        try connection.execute("BEGIN IMMEDIATE")
        do {
            let previous = try source(identity: document.identity)
            if let old, previous != old { throw LibraryError.changed }
            let id = previous?.id ?? UUID().uuidString
            try connection.rows("""
                INSERT INTO source VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET
                    title=excluded.title,author=excluded.author,imported=excluded.imported,revision=excluded.revision
                """, [id, document.kind.rawValue, title, document.author, document.identity,
                      String(Date().timeIntervalSince1970), UUID().uuidString, document.highlightURL ?? ""])
            try connection.rows("INSERT INTO preference(source) VALUES(?) ON CONFLICT(source) DO UPDATE SET enabled=1", [id])
            try connection.rows("DELETE FROM section WHERE source=?", [id])
            var position = 0
            for (index, section) in document.sections.enumerated() {
                try connection.rows("INSERT INTO section(source,ordinal,heading,location) VALUES(?,?,?,?)",
                                    [id, String(index), section.heading, section.location])
                let sectionID = connection.lastID
                for text in section.paragraphs {
                    try Task.checkCancellation()
                    let original = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    let normalized = PassageText.normalize(original)
                    if normalized.isEmpty { continue }
                    try connection.rows("INSERT INTO passage(section,position,original,normalized) VALUES(?,?,?,?)",
                                        [sectionID, String(position), original, normalized])
                    position += 1
                }
            }
            guard position > 0, let saved = try source(identity: document.identity) else { throw LibraryError.empty }
            try Task.checkCancellation()
            try connection.execute("COMMIT")
            return saved
        } catch {
            try? connection.execute("ROLLBACK")
            throw error
        }
    }

    func configure(_ source: ReadingSource, enabled: Bool, entireBook: Bool) throws {
        try db.rows("UPDATE preference SET enabled=?, entire=? WHERE source=?",
                    [enabled ? "1" : "0", source.isBook && entireBook ? "1" : "0", source.id])
    }

    func remove(_ source: ReadingSource) throws {
        try db.rows("DELETE FROM source WHERE id=?", [source.id])
    }

    func clear() throws { try db.execute("DELETE FROM source; VACUUM;") }

    func pastedText(_ source: ReadingSource) throws -> String {
        try db.rows("""
            SELECT original FROM passage p JOIN section s ON s.id=p.section
            WHERE s.source=? ORDER BY position
            """, [source.id]).map { $0[0] }.joined(separator: "\n\n")
    }
}
