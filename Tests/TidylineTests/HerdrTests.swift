import AppKit
import Testing
@testable import Tidyline

// Recorded style boundaries from Herdr's ANSI output for Codex CLI 0.180.
private let marker = "\u{1b}[0m\u{1b}[1m› \u{1b}[0m"
private let up = "            \u{1b}[0m\u{1b}[2m↑\u{1b}[0m"
private let down = "            \u{1b}[0m\u{1b}[2m↓\u{1b}[0m"
private func highlight(_ text: String) -> String { "\u{1b}[7m" + text + "\u{1b}[0m" }

private func composer(_ body: String, pane: String = "w2:p1", pid: Int = 42, footer: Bool = true) throws -> HerdrPrompt {
    let history = marker + "Older draft\r\n\r\n  Previous reply\r\n"
    let suffix = footer ? "\r\n \r\n  GPT-6.3 Astra · high · 87% left\r\n " : "\r\n "
    return try HerdrPrompt(pane: pane, terminal: "term1", pid: pid, visible: history + marker + body + suffix)
}

private final class FakeHerdr: HerdrConnection {
    var active: HerdrPrompt
    var writes: [String] = []
    init(_ initial: HerdrPrompt) { active = initial }
    func prompt() -> HerdrPrompt { active }
    func write(_ input: String, pane: String) {
        #expect(pane == active.pane)
        writes.append(input)
    }
}

@MainActor
private struct Host: SelectionTarget {
    func current() -> SelectionState { SelectionState(range: NSRange(location: 0, length: 0), text: "") }
    func writeDirectly(_ text: String) throws -> Bool { throw HerdrError.unsafe }
    func post(_ key: Int) throws { throw HerdrError.unsafe }
}

@MainActor
private func makeSelection(_ text: String, board: NSPasteboard, client: FakeHerdr) throws -> Selection {
    board.clearContents()
    board.setString(text, forType: .string)
    let target = try HerdrSelection(host: Host(), selected: nil, generation: board.changeCount, client: client, board: board)
    return try Selection(target: target, board: board) { false }
}

@Test @MainActor func herdrPastesOnlyTheSelectedWords() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let client = FakeHerdr(try composer("Hi Jo, " + highlight("we was") + " late."))
    let selection = try makeSelection("we was", board: board, client: client)
    let generation = board.changeCount
    let text = try await selection.read()
    #expect(text == "we was")
    try await selection.replace(text, with: "we were")
    #expect(client.writes == ["\u{1b}[200~we were\u{1b}[201~"])
    #expect(board.changeCount == generation)
}

@Test @MainActor func herdrRejectsChangesBeforeWriting() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let original = try composer(highlight("Test") + " Test")
    let client = FakeHerdr(original)
    let selection = try makeSelection("Test", board: board, client: client)
    for next in try [composer(highlight("Test") + " Test", pane: "w2:p2"),
                     composer(highlight("Test") + " Test", pid: 24),
                     composer("Test " + highlight("Test")), composer(highlight("Test again"))] {
        client.active = next
        await #expect(throws: SelectionError.changed) { try await selection.replace("Test", with: "Test.") }
    }
    client.active = original
    board.clearContents()
    board.setString("New copy", forType: .string)
    await #expect(throws: SelectionError.changed) { try await selection.replace("Test", with: "Test.") }
    #expect(client.writes.isEmpty)
}

@Test func herdrRejectsHistoryLostSelectionAndUnrelatedCopies() throws {
    let active = try composer(highlight("test test"))
    for value in ["test", "Older draft", "Previous reply", "", "random clipboard text"] {
        #expect(throws: HerdrError.mismatch) { try active.selectionText(value) }
    }
    #expect(throws: HerdrError.draft) { try composer("No highlight") }
    #expect(throws: HerdrError.draft) { try composer("Test\nnot indented " + highlight("reply")) }
    #expect(throws: HerdrError.draft) {
        try HerdrPrompt(pane: "a", terminal: "b", pid: 1, visible: marker + highlight("test") + "\n" + marker + "Other")
    }
    #expect(throws: HerdrError.draft) { try composer("\u{1b}[38;5;7mnot selected\u{1b}[0m") }
}

@Test func herdrAcceptsWrappedTextWithoutInventingLineBreaks() throws {
    let first = "sounds good, so I accept current step, record it and then let me know"
    let second = "so I can plan next step."
    let active = try composer(highlight(first + " ") + "\n  " + highlight(second))
    for separator in [" ", "\n  ", "\n", "\r\n  ", " \n  "] {
        let copied = first + separator + second
        #expect(try active.selectionText(copied) == copied)
    }
    for bad in [first, second, first + " other text", "Old draft", first + " " + second + "\nextra"] {
        #expect(throws: HerdrError.mismatch) { try active.selectionText(bad) }
    }
}

@Test @MainActor func herdrAcceptsScrolled877CharacterSelectionWithoutFooter() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let paragraphs = (1...4).map { "Paragraph \($0). " + String(repeating: "words ", count: 25) + "End." }
    let visible = paragraphs.joined(separator: "\n\n")
    let full = String(repeating: "x", count: 875 - visible.count) + "\n\n" + visible
    #expect(full.count == 877)
    let rows = paragraphs.enumerated().map { index, text in
        highlight(String(text.prefix(70))) + (index == 0 ? up : "") + "\r\n  " + highlight(String(text.dropFirst(70)))
    }
    let active = try composer(rows.joined(separator: "\r\n \r\n  "), footer: false)
    let client = FakeHerdr(active)
    let selection = try makeSelection(full, board: board, client: client)
    let text = try await selection.read()
    #expect(text == full)
    let result = "Simple English.\n\n- One\n- Two\n\n\tسلام 👋"
    try await selection.replace(text, with: result)
    #expect(client.writes == ["\u{1b}[200~" + result + "\u{1b}[201~"])
    #expect(throws: HerdrError.mismatch) { try active.selectionText(full + " extra") }
}

@Test func herdrHandlesSelectionsClippedBelowOrAtBothEnds() throws {
    let part = "Some selected text in a scrolling editor."
    let lower = try composer(highlight(part) + down, footer: false)
    #expect(try lower.selectionText(part + "\nMore") == part + "\nMore")
    #expect(throws: HerdrError.mismatch) { try lower.selectionText("Earlier " + part) }
    let middle = try composer(highlight(part) + up + "\n  " + highlight("Last visible row") + down, footer: false)
    let whole = "Earlier. " + part + "\nLast visible row.\nEnd."
    #expect(try middle.selectionText(whole) == whole)
}

@Test func herdrPreservesUnicodeAndChunksLargePastes() throws {
    let draft = "Before"
    let active = try composer(highlight(draft))
    let result = (0..<72).map { "\($0). Example — English, 日本語, فارسی, and 👋🏾." }.joined(separator: "\n")
    let input = try active.input(replacing: draft, with: result)
    let parts = input.components(separatedBy: "\u{1b}[201~\u{1b}[200~")
    #expect(parts.count > 3)
    #expect(parts.allSatisfy { $0.unicodeScalars.count < 1000 })
    #expect(parts.joined() == "\u{1b}[200~" + result + "\u{1b}[201~")
    for value in ["test\r", "\u{1b}[201~", "\u{03}", "\u{9b}", "\n\n"] {
        #expect(throws: HerdrError.unsafe) { try active.input(replacing: draft, with: value) }
    }
}
