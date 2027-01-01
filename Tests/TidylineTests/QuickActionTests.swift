import AppKit
import Carbon.HIToolbox
import Testing
@testable import Tidyline

@Test func shortcutRouting() {
    #expect(QuickAction.polish.destination(for: "Bonjour") == .polishInPlace)
    #expect(QuickAction.translate.destination(for: "Ciao") == .translation(.italian))
    #expect(QuickAction.translate.destination(for: "Hola") == .translation(.english))
    #expect(Polisher.instructions(for: .english).contains("into natural, ready-to-send English"))
    #expect(QuickAction.review.destination(for: "Hello") == .review)
    #expect(QuickAction.explain.destination(for: "Bonjour") == .explanation)
    #expect(ShortcutSet.off.binding(for: .explain) == nil)
    #expect(ShortcutSet.option.binding(for: .explain)?.label == "⌥E")
    #expect(QuickAction.save.destination(for: "Hello") == .save)
    #expect(QuickAction.search.destination(for: "") == .search)
    #expect(ShortcutSet.option.binding(for: .save)?.label == "⌥S")
    #expect(ShortcutSet.option.binding(for: .search)?.label == "⌥F")
    #expect(QuickAction.cancel.destination(for: "Hello") == .cancel)
    #expect(ShortcutSet.off.binding(for: .polish) == nil)
    #expect(ShortcutSet.option.binding(for: .polish)?.label == "⌥Space")
    for set in ShortcutSet.allCases where set != .off {
        let bindings = QuickAction.allCases.compactMap { set.binding(for: $0) }
        #expect(Set(bindings.map { "\($0.modifiers):\($0.key)" }).count == QuickAction.allCases.count)
    }
}

@MainActor
private final class TestField: SelectionTarget {
    let board = NSPasteboard.withUniqueName()
    var state = SelectionState(range: NSRange(location: 3, length: 4), text: "test")
    var focused = true
    var writable = true
    var interrupted = false
    var copies: [String] = []
    var writes: [String] = []
    var keys: [Int] = []

    func selection() throws -> Selection {
        try Selection(target: self, board: board) { self.interrupted }
    }

    func current() throws -> SelectionState {
        guard focused else { throw SelectionError.changed }
        return state
    }

    func writeDirectly(_ text: String) -> Bool {
        if writable { writes.append(text) }
        return writable
    }

    func post(_ key: Int) {
        keys.append(key)
        if key == kVK_ANSI_C, !copies.isEmpty {
            board.clearContents()
            board.setString(copies.removeFirst(), forType: .string)
        } else if key == kVK_ANSI_V, let text = board.string(forType: .string) {
            writes.append(text)
        }
    }
}

@Test @MainActor func directReplacementAvoidsClipboardAndSkipsUnchangedText() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    let before = field.board.changeCount
    let selection = try field.selection()
    let original = try await selection.read()
    #expect(original == "test")
    try await selection.replace(original, with: "test")
    try await selection.replace(original, with: "Test.")
    #expect(field.writes == ["Test."])
    #expect(field.keys.isEmpty)
    #expect(field.board.changeCount == before)
}

@Test @MainActor func rejectsEmptyAndStaleSelections() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    let selection = try field.selection()
    let original = try await selection.read()
    field.focused = false
    await #expect(throws: SelectionError.changed) { try await selection.replace(original, with: "Test.") }
    field.focused = true
    field.interrupted = true
    await #expect(throws: SelectionError.changed) { try await selection.replace(original, with: "Test.") }
    field.interrupted = false
    for changed in [SelectionState(range: NSRange(location: 4, length: 4), text: "test"),
                    SelectionState(range: field.state.range, text: "same")] {
        field.state = changed
        await #expect(throws: SelectionError.changed) { try await selection.replace(original, with: "Test.") }
    }
    field.state = SelectionState(range: NSRange(location: 2, length: 0), text: nil)
    #expect(throws: SelectionError.empty) { try field.selection() }
    field.state = SelectionState(range: nil, text: " \n")
    #expect(throws: SelectionError.empty) { try field.selection() }
    #expect(field.keys.isEmpty)
    #expect(field.writes.isEmpty)
}

@Test @MainActor func cancellationPreventsReplacement() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    let selection = try field.selection()
    let task = Task { try await selection.replace("test", with: "Test.") }
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(field.writes.isEmpty)
}

@Test @MainActor func fallbackPreservesAllPasteboardItemsAndTypes() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    let first = NSPasteboardItem(), second = NSPasteboardItem()
    first.setString("private", forType: .string)
    first.setData(Data([1, 2, 3]), forType: .rtf)
    second.setString("second", forType: .string)
    field.board.clearContents()
    #expect(field.board.writeObjects([first, second]))
    field.state = SelectionState(range: nil, text: nil)
    field.copies = ["test", "test", "test"]
    let selection = try field.selection()
    let original = try await selection.read()
    #expect(original == "test")
    #expect(field.board.pasteboardItems?.first?.string(forType: .string) == "private")
    try await selection.replace(original, with: "Test.")
    #expect(field.keys == [kVK_ANSI_C, kVK_ANSI_C, kVK_ANSI_C, kVK_ANSI_V])
    #expect(field.writes == ["Test."])
    let items = try #require(field.board.pasteboardItems)
    #expect(items.count == 2)
    #expect(items.first?.string(forType: .string) == "private")
    #expect(items.first?.data(forType: .rtf) == Data([1, 2, 3]))
    #expect(items.last?.string(forType: .string) == "second")
}

@Test @MainActor func fallbackRejectsStaleOrInconsistentCopies() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    field.state = SelectionState(range: nil, text: nil)
    field.board.clearContents()
    field.board.setString("private", forType: .string)
    let selection = try field.selection()
    await #expect(throws: SelectionError.copyFailed) { try await selection.read() }
    field.copies = ["test", "different"]
    await #expect(throws: SelectionError.changed) { try await selection.read() }
    field.copies = ["test", "test", "different"]
    let original = try await selection.read()
    await #expect(throws: SelectionError.changed) { try await selection.replace(original, with: "Test.") }
    #expect(field.board.string(forType: .string) == "private")
    #expect(field.writes.isEmpty)
}

@Test @MainActor func pasteLeavesNewerClipboardIntact() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    field.writable = false
    let selection = try field.selection()
    let task = Task { try await selection.replace("test", with: "Test.") }
    try await Task.sleep(for: .milliseconds(80))
    #expect(field.keys == [kVK_ANSI_V])
    field.board.clearContents()
    field.board.setString("new copy", forType: .string)
    try await task.value
    #expect(field.board.string(forType: .string) == "new copy")
}

@Test func partialSelectionsKeepWordBoundaries() {
    #expect(SelectionState.preservingSpacing(of: " hello  ", in: "Hello") == " Hello  ")
    #expect(SelectionState.preservingSpacing(of: "Hi\n", in: " Hi!\n") == "Hi!\n")
}

@Test @MainActor func escapeDuringCopyStillRestoresClipboard() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    field.state = SelectionState(range: nil, text: nil)
    field.board.clearContents()
    field.board.setString("original", forType: .string)
    let selection = try field.selection()
    let task = Task { try await selection.read() }
    while field.keys.isEmpty { await Task.yield() }
    task.cancel()
    field.board.clearContents()
    field.board.setString("selected", forType: .string)
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(field.board.string(forType: .string) == "original")
    #expect(field.writes.isEmpty)
}

@Test @MainActor func documentRolesOnlyAllowReading() {
    for role in ["AXWebArea", "AXDocument", "AXPDFView", kAXGroupRole, kAXScrollAreaRole, kAXStaticTextRole] {
        #expect(FocusedField.supports(role: role, writable: false, reading: true))
        #expect(!FocusedField.supports(role: role, writable: false, reading: false))
    }
    #expect(!FocusedField.supports(role: kAXButtonRole, writable: false, reading: true))
}

@Test @MainActor func readOnlyCaptureNeverPastes() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    field.writable = false
    field.board.clearContents()
    field.board.setString("previous", forType: .string)
    #expect(try await field.selection().read() == "test")
    #expect(field.keys.isEmpty)
    field.state = SelectionState(range: nil, text: nil)
    field.copies = ["Article", "Article"]
    #expect(try await field.selection().read() == "Article")
    #expect(field.keys == [kVK_ANSI_C, kVK_ANSI_C])
    #expect(field.writes.isEmpty)
    #expect(field.board.string(forType: .string) == "previous")
}

@Test @MainActor func translationReadsEditableTextWithoutWritingOrPasting() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    let text = "Bonjour, comment ça va ?"
    field.state = SelectionState(range: NSRange(location: 0, length: text.utf16.count), text: text)
    let original = try await field.selection().read()
    #expect(QuickAction.translate.readsDocument)
    #expect(QuickAction.translate.destination(for: original) == .translation(.french))
    #expect(!QuickAction.polish.readsDocument)
    #expect(field.keys.isEmpty && field.writes.isEmpty)
    #expect(field.state.text == text)
}

@Test @MainActor func translationReadsChatOrBrowserSelectionDespiteEmptyComposer() async throws {
    let field = TestField()
    defer { field.board.releaseGlobally() }
    let text = "Je ne vois que onze documents."
    field.board.clearContents()
    field.board.setString("existing clipboard", forType: .string)
    for bundle in ["ru.keepcoder.Telegram", "org.telegram.desktop", "net.whatsapp.WhatsApp",
                   "com.microsoft.teams2", "com.microsoft.teams", "com.google.Chrome",
                   "com.apple.Safari", "com.microsoft.edgemac", "org.mozilla.firefox"] {
        let fallback = FocusedField.allowsWindowCopy(action: .translate, bundle: bundle)
        #expect(fallback)
        #expect(!FocusedField.allowsWindowCopy(action: .polish, bundle: bundle))
        #expect(!FocusedField.allowsWindowCopy(action: .review, bundle: bundle))
        field.state = FocusedField.readState(text: "", range: NSRange(location: 0, length: 0), document: fallback)
        field.copies = [text, text]
        field.keys = []
        let original = try await field.selection().read()
        #expect(original == text)
        #expect(QuickAction.translate.destination(for: original) == .translation(.french))
        #expect(field.keys == [kVK_ANSI_C, kVK_ANSI_C])
        #expect(field.board.string(forType: .string) == "existing clipboard")
        #expect(field.writes.isEmpty)
    }
    #expect(!FocusedField.allowsWindowCopy(action: .translate, bundle: "com.apple.Terminal"))
    #expect(!FocusedField.allowsWindowCopy(action: .translate, bundle: nil))
}
