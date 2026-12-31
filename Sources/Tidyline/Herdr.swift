import AppKit

// Codex copies the actual mouse selection, including parts above/below the
// viewport. It keeps that selection active for the next bracketed paste.
// The terminal snapshot is a guard, never a source of replacement text.
enum HerdrError: LocalizedError {
    case selection, draft, mismatch, unavailable, unsafe, unconfirmed

    var errorDescription: String? {
        switch self {
        case .selection: "Drag over the text in Codex, release the mouse, then use the shortcut within 15 seconds."
        case .draft: "No editable Codex selection found. Select text in the prompt, or paste it into Tidyline."
        case .mismatch: "The clipboard and the Codex highlight differ. Select the text again."
        case .unavailable: "Couldn’t verify a focused Codex prompt in Herdr. Paste the draft into Tidyline."
        case .unsafe: "This selection needs manual review. Paste the original text into Tidyline."
        case .unconfirmed: "Check the Herdr draft. Tidyline couldn’t confirm the edit."
        }
    }
}

struct HerdrPrompt: Equatable {
    let pane: String
    let terminal: String
    let pid: Int
    private let snapshot: [String]
    private let highlighted: String
    private let clippedAbove: Bool
    private let clippedBelow: Bool

    init(pane: String, terminal: String, pid: Int, visible: String) throws {
        // Read bottom-up to exclude transcript highlights. A tall composer
        // has no status bar. Its first visible row still starts with bold ›.
        var body: [TerminalRow] = []
        for raw in visible.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).reversed() {
            let row = TerminalRow(String(raw))
            body.append(row)
            if row.text.hasPrefix("›") { break }
        }
        body.reverse()
        guard let marker = body.first, marker.composer,
              let first = body.firstIndex(where: { !$0.selection.isEmpty }),
              let last = body.lastIndex(where: { !$0.selection.isEmpty }),
              body[...last].dropFirst().allSatisfy({ $0.text.hasPrefix("  ") || $0.isBlank }),
              body[first...last].allSatisfy({ !$0.selection.isEmpty || $0.isBlank })
        else { throw HerdrError.draft }
        self.pane = pane
        self.terminal = terminal
        self.pid = pid
        // Retain offsets and attributes too. Moving to a different occurrence
        // of the same words must invalidate an in-flight edit.
        snapshot = body[...last].map(\.raw)
        highlighted = Self.compact(body[first...last].map(\.selection).joined())
        clippedAbove = marker.up && first == 0 && marker.startsSelected
        clippedBelow = body[last].down && body[last].endsSelected
        guard !highlighted.isEmpty else { throw HerdrError.draft }
    }

    private static func compact(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }

    func selectionText(_ copied: String) throws -> String {
        let compact = Self.compact(copied)
        // The highlight omits line breaks and may contain terminal padding.
        // Allow hidden text only on the edge marked with a scroll indicator.
        let matches: Bool
        switch (clippedAbove, clippedBelow) {
        case (false, false): matches = compact == highlighted
        case (true, false): matches = compact.hasSuffix(highlighted)
        case (false, true): matches = compact.hasPrefix(highlighted)
        case (true, true): matches = compact.contains(highlighted)
        }
        guard matches else { throw HerdrError.mismatch }
        guard !copied.contains("[Pasted Content ") else { throw HerdrError.unsafe }
        return copied
    }

    func input(replacing copied: String, with result: String) throws -> String {
        _ = try selectionText(copied)
        let text = result.replacingOccurrences(of: "\r\n", with: "\n")
        // Permit literal paragraph breaks and tabs inside bracketed paste,
        // never a raw Return or an escape that could end the paste early.
        guard !Draft(message: text).isBlank, text.unicodeScalars.allSatisfy({
            $0 == "\n" || $0 == "\t" || ($0.value >= 32 && !(127...159).contains($0.value))
        }) else { throw HerdrError.unsafe }
        // Codex collapses individual pastes over 1,000 Unicode scalars into
        // placeholders. Keep the entire sequence in one Herdr request.
        let scalars = text.unicodeScalars
        var position = scalars.startIndex
        var input = ""
        while position != scalars.endIndex {
            let next = scalars.index(position, offsetBy: 900, limitedBy: scalars.endIndex) ?? scalars.endIndex
            input += "\u{1b}[200~" + String(scalars[position..<next]) + "\u{1b}[201~"
            position = next
        }
        return input
    }
}

// Decode just the SGR attributes Codex uses for the prompt, inverse-video
// selection and dim scroll indicators. Ignore palette and RGB color values.
private struct TerminalRow {
    let raw: String
    var text = ""
    var selection = ""
    var composer = false
    var up = false
    var down = false
    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
    var startsSelected: Bool {
        text.dropFirst().drop(while: \.isWhitespace).starts(with: selection.drop(while: \.isWhitespace))
    }
    var endsSelected: Bool {
        text.dropLast().trimmingCharacters(in: .whitespaces).hasSuffix(selection.trimmingCharacters(in: .whitespaces))
    }

    init(_ raw: String) {
        self.raw = raw
        var bold = false, inverse = false, dim = false
        let spans = raw.components(separatedBy: "\u{1b}[")
        text = spans[0]
        for span in spans.dropFirst() {
            guard let m = span.firstIndex(of: "m") else { continue }
            let codes = span[..<m].split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
            var i = 0
            while i < codes.count {
                switch codes[i] {
                case 0: bold = false; inverse = false; dim = false
                case 1: bold = true
                case 2: dim = true
                case 7: inverse = true
                case 22: bold = false; dim = false
                case 27: inverse = false
                case 38, 48, 58:
                    if i + 1 < codes.count { i += codes[i + 1] == 2 ? 4 : 2 }
                default: break
                }
                i += 1
            }
            let content = span[span.index(after: m)...]
            if text.isEmpty && bold && !inverse && content.hasPrefix("›") { composer = true }
            text += content
            if inverse { selection += content }
            if dim && !inverse {
                if content.hasSuffix("↑") { up = true }
                if content.hasSuffix("↓") { down = true }
            }
        }
    }
}

protocol HerdrConnection {
    func prompt() throws -> HerdrPrompt
    func write(_ input: String, pane: String) throws
}

// Herdr 0.9.5 accepts one newline-delimited JSON request per local connection.
struct HerdrClient: HerdrConnection {
    let path: String

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        path = home.appendingPathComponent(".config/herdr/herdr.sock").path
    }

    func prompt() throws -> HerdrPrompt {
        guard let pane = try request("pane.current")["pane"] as? [String: Any],
              pane["focused"] as? Bool == true, pane["agent"] as? String == "codex",
              let id = pane["pane_id"] as? String, let terminal = pane["terminal_id"] as? String,
              (pane["scroll"] as? [String: Any])?["offset_from_bottom"] as? Int == 0,
              let read = try request("pane.read", ["pane_id": id, "source": "visible",
                                                     "format": "ansi", "strip_ansi": false])["read"] as? [String: Any],
              read["pane_id"] as? String == id, let text = read["text"] as? String,
              let info = try request("pane.process_info", ["pane_id": id])["process_info"] as? [String: Any],
              info["pane_id"] as? String == id,
              let processes = info["foreground_processes"] as? [[String: Any]],
              let pid = info["foreground_process_group_id"] as? Int,
              processes.contains(where: { $0["pid"] as? Int == pid && $0["name"] as? String == "codex" })
        else { throw HerdrError.unavailable }
        return try HerdrPrompt(pane: id, terminal: terminal, pid: pid, visible: text)
    }

    func write(_ input: String, pane: String) throws {
        let reply = try? request("pane.send_text", ["pane_id": pane, "text": input])
        guard reply?["type"] as? String == "ok" else { throw HerdrError.unconfirmed }
    }

    private func request(_ method: String, _ params: [String: Any] = [:]) throws -> [String: Any] {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8) + [UInt8(0)]
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw HerdrError.unavailable }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw HerdrError.unavailable }
        defer { close(fd) }
        var timeout = timeval(tv_sec: 0, tv_usec: 180_000)
        var yes: Int32 = 1
        let size = socklen_t(MemoryLayout<timeval>.size)
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, 4) == 0,
              setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, size) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, size) == 0
        else { throw HerdrError.unavailable }
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        var uid: uid_t = 0, gid: gid_t = 0
        guard status == 0, getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { throw HerdrError.unavailable }
        let id = UUID().uuidString
        var data = try JSONSerialization.data(withJSONObject: ["id": id, "method": method, "params": params])
        data.append(10)
        let sent = data.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
        guard sent == data.count else { throw HerdrError.unavailable }
        var response = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while response.last != 10 && response.count < 2_097_152 {
            let count = recv(fd, &buffer, buffer.count, 0)
            guard count > 0 else { throw HerdrError.unavailable }
            response.append(contentsOf: buffer.prefix(count))
        }
        guard let envelope = try? JSONSerialization.jsonObject(with: response) as? [String: Any],
              envelope["id"] as? String == id, let result = envelope["result"] as? [String: Any]
        else { throw HerdrError.unavailable }
        return result
    }
}

// Track only clipboard generation numbers while iTerm is active. Contents are
// read on an explicit shortcut, after confirming a Codex pane is focused.
@MainActor
final class TerminalCopies {
    static let bundleID = "com.googlecode.iterm2"
    private var generation: Int?
    private var changed: ContinuousClock.Instant?
    private var monitor: Task<Void, Never>?

    func enable(_ enabled: Bool) {
        monitor?.cancel()
        generation = nil
        changed = nil
        guard enabled else { return }
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                self?.sample()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func sample() {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.bundleID else {
            generation = nil
            changed = nil
            return
        }
        let count = NSPasteboard.general.changeCount
        if let generation, generation != count { changed = .now }
        generation = count
    }

    func target(for field: FocusedField) throws -> any SelectionTarget {
        guard field.isITermScreen else { return field }
        sample()
        let host = try field.current()
        if let text = host.text, !Draft(message: text).isBlank {
            return try HerdrSelection(host: field, selected: text, generation: nil)
        }
        guard let changed, changed.duration(to: .now) < .seconds(15),
              let generation else { throw HerdrError.selection }
        return try HerdrSelection(host: field, selected: nil, generation: generation)
    }
}

@MainActor
struct HerdrSelection: SelectionTarget {
    let host: any SelectionTarget
    let generation: Int?
    let copied: String
    let prompt: HerdrPrompt
    let client: any HerdrConnection
    let board: NSPasteboard

    init(host: any SelectionTarget, selected: String?, generation: Int?,
         client: any HerdrConnection = HerdrClient(), board: NSPasteboard = .general) throws {
        self.host = host
        self.client = client
        self.board = board
        self.generation = generation
        prompt = try client.prompt()
        let originalSelection: String
        if let selected {
            originalSelection = selected
        } else {
            guard board.changeCount == generation,
                  board.types?.contains(.init("org.nspasteboard.ConcealedType")) == false,
                  let text = board.string(forType: .string), board.changeCount == generation
            else { throw HerdrError.selection }
            originalSelection = text
        }
        copied = try prompt.selectionText(originalSelection)
    }

    func current() throws -> SelectionState {
        let state = try host.current()
        if let generation {
            guard generation == board.changeCount,
                  state.text?.isEmpty != false else { throw SelectionError.changed }
        } else if state.text != copied { throw SelectionError.changed }
        guard try client.prompt() == prompt else { throw SelectionError.changed }
        return SelectionState(range: nil, text: copied)
    }

    func writeDirectly(_ text: String) throws -> Bool {
        let input = try prompt.input(replacing: copied, with: text)
        try client.write(input, pane: prompt.pane)
        return true
    }

    func post(_ key: Int) throws { throw HerdrError.unsafe }
}
