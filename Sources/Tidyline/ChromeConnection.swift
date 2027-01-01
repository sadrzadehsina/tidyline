import AppKit
import ReadingBridge

struct BrowserRequest: Decodable, Sendable {
    enum Action: String, Decodable { case status, save, remove, explain }
    let action: Action
    let url: String
    var title: String?
    var author: String?
    var sections: [ReadingSection]?
    var selection: String?

    func process(in library: ReadingLibrary,
                 explain: @MainActor @Sendable (String, ReadingOrigin) -> Void) async throws -> BrowserReply {
        guard let identity = ReadingSource.webIdentity(url), !url.contains("\0") else { throw LibraryError.unsupported }
        switch action {
        case .save:
            guard let title, let sections else { throw LibraryError.empty }
            try await library.save(ReadingDocument(identity: identity, title: title, author: author ?? "", sections: sections))
        case .remove:
            if let source = try await library.source(identity: identity) { try await library.remove(source) }
        case .explain:
            guard let selection, !Draft(message: selection).isBlank else { throw SelectionError.empty }
            await explain(selection, ReadingOrigin(identity: identity, title: title))
        case .status: break
        }
        let source = try await library.source(identity: identity)
        return BrowserReply(enabled: source?.enabled == true, saved: source != nil)
    }
}

struct BrowserReply: Codable {
    var enabled = false
    var saved = false
    var error: String?
}

@MainActor
enum ChromeConnection {
    static let helper = Bundle.main.bundleURL.appending(path: "Contents/Helpers/TidylineHost")
    static let manifest = URL.applicationSupportDirectory.appending(path: "Google/Chrome/NativeMessagingHosts/\(Bridge.name).json")
    private static var listening = false

    static func registration(for helper: URL) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "name": Bridge.name, "description": "Tidyline Reading Library", "path": helper.path,
            "type": "stdio", "allowed_origins": [Bridge.origin]
        ], options: [.sortedKeys, .prettyPrinted])
    }

    static func connect() throws {
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw Bridge.Failure.unavailable }
        try FileManager.default.createDirectory(at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try registration(for: helper).write(to: manifest, options: .atomic)
        try start()
    }

    static func start() throws {
        guard !listening, (try? Data(contentsOf: manifest)) == (try registration(for: helper)) else { return }
        try Bridge.listenForChrome { data in
            let reply: BrowserReply
            do {
                let request = try JSONDecoder().decode(BrowserRequest.self, from: data)
                reply = try await request.process(in: .shared) { text, origin in
                    PassageWindow.explain(text, source: NSWorkspace.shared.frontmostApplication, origin: origin)
                }
                if request.action == .save || request.action == .remove {
                    await MainActor.run { NotificationCenter.default.post(name: LibraryWindow.changed, object: nil) }
                }
            } catch {
                reply = BrowserReply(error: error.localizedDescription)
            }
            return (try? JSONEncoder().encode(reply)) ?? Bridge.unavailable
        }
        listening = true
    }
}
