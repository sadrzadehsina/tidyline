import AppKit
import Carbon.HIToolbox

enum SelectionError: LocalizedError {
    case changed, unsupported, unreadable, empty, clipboard, copyFailed

    var errorDescription: String? {
        switch self {
        case .changed: "Selection changed. Nothing was replaced."
        case .unsupported: "Select text in an editable message field and try again."
        case .unreadable: "Can’t read this selection. Try copying the text into Tidyline."
        case .empty: "Select some text first."
        case .clipboard: "Couldn’t preserve the clipboard. Try copying the draft into Tidyline."
        case .copyFailed: "Couldn’t copy the selection. Try pasting it into Tidyline."
        }
    }
}

private extension AXUIElement {
    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value
    }

    func element(_ name: String) -> AXUIElement? {
        guard let value = attribute(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func writable(_ name: String) -> Bool {
        var allowed = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, name as CFString, &allowed) == .success && allowed.boolValue
    }

    var selectionRange: NSRange? {
        guard let value = attribute(kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0
        else { return nil }
        return NSRange(location: range.location, length: range.length)
    }
}

// An intervening click or key press can change chats even if the same view is reused.
struct InputStamp: Equatable {
    private let counts = [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown].map {
        CGEventSource.counterForEventType(.hidSystemState, eventType: $0)
    }
}

struct SelectionState: Equatable {
    let range: NSRange?
    let text: String?

    // A partial selection can include the separator before the next word.
    static func preservingSpacing(of original: String, in replacement: String) -> String {
        let leading = original.prefix(while: \.isWhitespace)
        let trailing = original.reversed().prefix(while: \.isWhitespace).reversed()
        return String(leading) + replacement.trimmingCharacters(in: .whitespacesAndNewlines) + String(trailing)
    }

    func validate() throws {
        if range?.length == 0 || text.map({ Draft(message: $0).isBlank }) == true {
            throw SelectionError.empty
        }
    }
}

@MainActor
protocol SelectionTarget {
    func current() throws -> SelectionState
    func writeDirectly(_ text: String) throws -> Bool
    func post(_ key: Int) throws
}

@MainActor
struct FocusedField: SelectionTarget {
    private let pid: pid_t
    private let app: AXUIElement
    private let window: AXUIElement
    private let field: AXUIElement
    private let directlyWritable: Bool
    let isITermScreen: Bool
    private let reading: Bool
    private let document: Bool
    private let windowOnly: Bool

    static func supports(role: String, writable: Bool, reading: Bool) -> Bool {
        if [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role) || writable { return true }
        return reading && ["AXWebArea", "AXDocument", "AXPDFView", kAXScrollAreaRole,
                           kAXGroupRole, kAXStaticTextRole, kAXLayoutAreaRole].contains(role)
    }

    // Chat bubbles may leave focus on an empty composer or expose only the window.
    // Restrict this fallback to read-only translation and explicit highlight capture.
    static func allowsWindowCopy(action: QuickAction, bundle: String?) -> Bool {
        guard action == .translate || action == .save, let bundle else { return false }
        return ["ru.keepcoder.Telegram", "org.telegram.desktop", "net.whatsapp.WhatsApp",
                "com.microsoft.teams", "com.microsoft.teams2", "com.google.Chrome",
                "com.apple.Safari", "com.microsoft.edgemac", "org.mozilla.firefox"].contains(bundle)
    }

    static func readState(text: String?, range: NSRange?, document: Bool) -> SelectionState {
        if document {
            return SelectionState(range: nil, text: text == "" ? nil : text)
        }
        return SelectionState(range: range, text: text)
    }

    init(action: QuickAction) throws {
        let reading = action.readsDocument
        let unavailable = reading ? SelectionError.unreadable : SelectionError.unsupported
        guard !IsSecureEventInputEnabled(), let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier else { throw unavailable }
        let pid = front.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        guard let window = app.element(kAXFocusedWindowAttribute) else { throw unavailable }
        let focused = app.element(kAXFocusedUIElementAttribute)
        let field = focused ?? window
        let role = field.attribute(kAXRoleAttribute) as? String ?? ""
        let writable = field.writable(kAXSelectedTextAttribute)
        let copyFallback = Self.allowsWindowCopy(action: action, bundle: front.bundleIdentifier)
        guard field.attribute(kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              field.attribute("AXProtectedContent") as? Bool != true,
              copyFallback || (focused != nil && Self.supports(role: role, writable: writable, reading: reading))
        else { throw unavailable }
        self.reading = reading
        windowOnly = focused == nil
        document = copyFallback || (reading && !Self.supports(role: role, writable: false, reading: false))
        self.isITermScreen = front.bundleIdentifier == TerminalCopies.bundleID && role == kAXTextAreaRole
        self.pid = pid
        self.app = app
        self.window = window
        self.field = field
        directlyWritable = writable
    }

    func current() throws -> SelectionState {
        guard !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let currentWindow = app.element(kAXFocusedWindowAttribute), CFEqual(window, currentWindow)
        else { throw SelectionError.changed }
        let focused = app.element(kAXFocusedUIElementAttribute)
        let currentField = focused ?? currentWindow
        guard windowOnly == (focused == nil), CFEqual(field, currentField),
              currentField.attribute(kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              currentField.attribute("AXProtectedContent") as? Bool != true
        else { throw SelectionError.changed }
        let text = currentField.attribute(kAXSelectedTextAttribute) as? String
        // A visible selection can coexist with an unrelated zero-length caret.
        return Self.readState(text: text, range: document ? nil : currentField.selectionRange, document: document)
    }

    func writeDirectly(_ text: String) throws -> Bool {
        guard !reading else { throw SelectionError.unsupported }
        guard directlyWritable else { return false }
        let status = AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, text as CFString)
        switch status {
        case .success: return true
        case .attributeUnsupported, .notImplemented: return false
        // A timeout can mean the edit happened. Never retry an ambiguous write.
        default: throw SelectionError.unsupported
        }
    }

    func post(_ key: Int) throws {
        guard !reading || key == kVK_ANSI_C else { throw SelectionError.unsupported }
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
        else { throw SelectionError.unsupported }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
    }
}

@MainActor
struct Selection {
    private let target: any SelectionTarget
    private let state: SelectionState
    private let board: NSPasteboard
    private let interrupted: () -> Bool

    init(target: any SelectionTarget, board: NSPasteboard = .general,
         interrupted: @escaping () -> Bool) throws {
        self.target = target
        self.board = board
        self.interrupted = interrupted
        state = try target.current()
        try state.validate()
    }

    private func checkFocus() throws {
        try Task.checkCancellation()
        guard try target.current() == state, !interrupted() else { throw SelectionError.changed }
    }

    func read() async throws -> String {
        try checkFocus()
        if let text = state.text { return text }
        // Without AX text, confirm the same selection twice before sending anything
        // to Codex. An unrelated pasteboard update must not become the draft.
        let text = try await copySelection()
        guard try await copySelection() == text else { throw SelectionError.changed }
        return text
    }

    private func copySelection() async throws -> String {
        let snapshot = try ClipboardSnapshot(board)
        try checkFocus()
        guard board.changeCount == snapshot.count else { throw SelectionError.changed }
        try target.post(kVK_ANSI_C)
        for _ in 0..<35 {
            if board.changeCount != snapshot.count {
                let copied = board.changeCount
                let concealed = board.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true
                let text = concealed ? nil : board.string(forType: .string)
                // Escape can arrive while the other app is still processing Copy.
                if !interrupted() || Task.isCancelled { snapshot.restore(ifUnchanged: copied) }
                try checkFocus()
                guard let text, !Draft(message: text).isBlank,
                      state.range.map({ $0.length == text.utf16.count }) ?? true
                else { throw SelectionError.copyFailed }
                return text
            }
            // Wait for the posted Copy even when cancelled, so we can restore the clipboard.
            await withCheckedContinuation { continuation in
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(10)) { continuation.resume() }
            }
        }
        throw SelectionError.copyFailed
    }

    func replace(_ original: String, with result: String, didPaste: () -> Void = {}) async throws {
        try checkFocus()
        if original == result { return }
        if let text = state.text {
            guard text == original else { throw SelectionError.changed }
            if try target.writeDirectly(result) { return }
        } else {
            guard try await copySelection() == original else { throw SelectionError.changed }
        }

        let snapshot = try ClipboardSnapshot(board)
        try checkFocus()
        guard board.changeCount == snapshot.count else { throw SelectionError.changed }
        let cleared = board.clearContents()
        guard board.setString(result, forType: .string) else {
            snapshot.restore(ifUnchanged: cleared)
            throw SelectionError.clipboard
        }
        let written = board.changeCount
        defer { snapshot.restore(ifUnchanged: written) }
        try checkFocus()
        guard board.changeCount == written else { throw SelectionError.changed }
        try target.post(kVK_ANSI_V)
        didPaste()
        // Paste is asynchronous. Do not restore over a newer clipboard.
        try? await Task.sleep(for: .milliseconds(350))
    }
}

@MainActor
struct ClipboardSnapshot {
    private let board: NSPasteboard
    let count: Int
    private let items: [NSPasteboardItem]

    init(_ board: NSPasteboard) throws {
        self.board = board
        count = board.changeCount
        items = try (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                // AppKit advertises converted types (e.g. UTF-16) even when
                // only the original representation can actually be read.
                guard let data = item.data(forType: type) else { continue }
                guard copy.setData(data, forType: type) else { throw SelectionError.clipboard }
            }
            guard !copy.types.isEmpty else { throw SelectionError.clipboard }
            return copy
        }
        guard count == board.changeCount else { throw SelectionError.changed }
    }

    func restore(ifUnchanged expected: Int) {
        guard board.changeCount == expected else { return }
        board.clearContents()
        if !items.isEmpty { board.writeObjects(items) }
    }
}

extension FocusedField {
    static func canReadNearby(bundle: String?, role: String?, editable: Bool, enabled: Bool) -> Bool {
        guard enabled, !editable else { return false }
        switch bundle {
        case "com.google.Chrome": return role == "AXWebArea"
        case "com.apple.Preview": return ["AXPDFView", "AXDocument", kAXStaticTextRole].contains(role)
        default: return false
        }
    }

    private func documentIdentity(bundle: String?) -> String? {
        func address(_ element: AXUIElement, _ key: String) -> String? {
            let value = element.attribute(key)
            return (value as? URL)?.absoluteString ?? value as? String
        }
        if bundle == "com.google.Chrome" {
            var node: AXUIElement? = field
            for _ in 0..<12 {
                guard let current = node else { break }
                if current.attribute(kAXRoleAttribute) as? String == "AXWebArea",
                   let url = address(current, kAXURLAttribute) {
                    return ReadingSource.webIdentity(url)
                }
                node = current.element(kAXParentAttribute)
            }
        }
        guard let value = address(window, kAXDocumentAttribute) else { return nil }
        if bundle == "com.google.Chrome", let identity = ReadingSource.webIdentity(value) { return identity }
        let url = value.hasPrefix("/") ? URL(fileURLWithPath: value) : URL(string: value)
        guard let url, url.isFileURL, ["pdf", "epub"].contains(url.pathExtension.lowercased()) else { return nil }
        return url.standardizedFileURL.absoluteString
    }

    func selectionOrigin() -> ReadingOrigin {
        guard reading, document, (try? current()) != nil else { return ReadingOrigin() }
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        guard let identity = documentIdentity(bundle: bundle) else { return ReadingOrigin() }
        return ReadingOrigin(identity: identity, title: window.attribute(kAXTitleAttribute) as? String)
    }

    func readingOrigin(for passage: String) async -> ReadingOrigin {
        var origin = selectionOrigin()
        guard let identity = origin.identity else { return origin }
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        guard let source = try? await ReadingLibrary.shared.source(identity: identity),
              Self.canReadNearby(bundle: bundle, role: field.attribute(kAXRoleAttribute) as? String,
                                 editable: directlyWritable || field.writable(kAXValueAttribute)
                                    || field.attribute("AXEditable") as? Bool == true,
                                 enabled: source.enabled),
              (try? current())?.text == passage, documentIdentity(bundle: bundle) == identity,
              let range = field.selectionRange, range.length == passage.utf16.count,
              let count = field.attribute(kAXNumberOfCharactersAttribute) as? Int,
              range.location <= count, range.length <= count - range.location else { return origin }
        let start = max(0, range.location - 2600)
        let end = NSMaxRange(range)
        let after = source.isBook ? 0 : min(1300, count - end)
        var span = CFRange(location: start, length: end + after - start)
        var value: CFTypeRef?
        guard let parameter = AXValueCreate(.cfRange, &span),
              AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString,
                                                         parameter, &value) == .success,
              let text = value as? NSString, text.length == span.length,
              text.substring(with: NSRange(location: range.location - start, length: range.length)) == passage,
              (try? current())?.text == passage, documentIdentity(bundle: bundle) == identity else { return origin }
        let left = text.substring(to: range.location - start).split(whereSeparator: \.isNewline).suffix(2)
        let right = text.substring(from: end - start).split(whereSeparator: \.isNewline).prefix(1)
        let nearby = (Array(left) + Array(right)).joined(separator: "\n")
        origin.nearby = nearby.isEmpty ? nil : nearby
        return origin
    }
}
