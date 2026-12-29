import Foundation
import Testing
@testable import Tidyline

@Test func restrictsCLI() throws {
    let args = CodexCLI.arguments(schema: URL(fileURLWithPath: "/tmp/schema.json"), action: .polish)
    #expect(args.first == "exec")
    #expect(args.last == "-")
    for flag in ["--ephemeral", "--ignore-user-config", "--no-read-memories", "--no-subagents", "--output-schema"] {
        #expect(args.contains(flag))
    }
    #expect(args.contains("read-only"))
    #expect(args.contains("approval_policy=\"never\""))
    let object = try #require(try JSONSerialization.jsonObject(with: Polisher.schema()) as? [String: Any])
    #expect(object["required"] as? [String] == ["polished", "fixes"])
    #expect(object["additionalProperties"] as? Bool == false)
}

@Test func rejectsBlankMessage() async {
    await #expect(throws: PolishError.blank) {
        try await Polisher.revise(Draft(message: " \t\n"), action: .polish)
    }
}

private func stream(_ revision: Revision) throws -> Data {
    let text = String(decoding: try JSONEncoder().encode(revision), as: UTF8.self)
    var data = Data("diagnostic\n{\"type\":\"turn.started\"}\n".utf8)
    data.append(try JSONSerialization.data(withJSONObject: [
        "type": "item.completed",
        "item": ["type": "agent_message", "phase": "final_answer", "text": text]
    ]))
    data.append(Data("\n{\"type\":\"turn.completed\"}\n".utf8))
    return data
}

@Test func handlesStructuredResponse() throws {
    for revision in [Example.revision, Revision(polished: "Hi “Jo”!\nSee you tomorrow 🐱", fixes: [])] {
        #expect(try Polisher.decode(stream(revision)) == revision)
    }
}

@Test func filtersUnsupportedNotes() {
    let noise = Revision.Fix(before: "did", after: "does", why: "Wrong example")
    let result = Revision(polished: Example.revision.polished, fixes: [noise] + Example.revision.fixes)
    #expect(Polisher.checked(result, for: Example.draft, action: .polish) == Example.revision)
}

@Test func invalidAndIncomplete() {
    for payload in ["{}", #"{"type":"turn.started"}"#, ""] {
        #expect(throws: PolishError.incomplete) { try Polisher.decode(Data(payload.utf8)) }
    }
    #expect(throws: PolishError.incomplete) {
        try Polisher.decode(stream(Revision(polished: "  ", fixes: [])))
    }
    #expect(throws: PolishError.limit) {
        try Polisher.decode(Data(#"{"type":"turn.failed","message":"usage limit reached"}"#.utf8))
    }
    #expect(CodexCLI.failure(Data("Not logged in".utf8)) == .signedOut)
}

private func fixture(_ script: String) throws -> CodexCLI {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try ("#!/bin/sh\n" + script).write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    return CodexCLI(executable: url)
}

@Test func sendsOnlyJSONThroughStdin() async throws {
    let cli = try fixture("""
        if [ "$1" = login ]; then echo 'Logged in using ChatGPT' >&2; exit 0; fi
        test -f revision.json || exit 1
        cat
        """)
    defer { try? FileManager.default.removeItem(at: cli.executable) }
    try await cli.checkLogin()
    let draft = Draft(message: String(repeating: "Hi 🐱\n", count: 30000), prompt: "Keep quotes and $symbols.")
    let data = try await cli.edit(draft, action: .french)
    #expect(try JSONDecoder().decode(Draft.self, from: data) == draft)
}

@Test func rejectsAPIKeyLogin() async throws {
    let cli = try fixture("echo 'Logged in using an API key' >&2")
    defer { try? FileManager.default.removeItem(at: cli.executable) }
    await #expect(throws: PolishError.signedOut) { try await cli.checkLogin() }
}

@Test func cancellationStopsProcess() async throws {
    let cli = try fixture("exec sleep 12")
    defer { try? FileManager.default.removeItem(at: cli.executable) }
    let task = Task { try await cli.edit(Example.draft, action: .polish) }
    try await Task.sleep(for: .milliseconds(150))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func detectsFrenchAndItalian() {
    for text in ["Salut, ça va ?", "Bonjour !", "Merci", "Coucou 🥐", "Je t’aime",
                 "Tu veux que je te prenne un café en chemin ?", "À demain !"] {
        #expect(MessageAction.detect(text) == .french)
    }
    for text in ["Ciao!", "Grazie mille", "Ci vediamo domani alle dieci?", "A domani",
                 "Vuoi che ti prenda un caffè per strada?"] {
        #expect(MessageAction.detect(text) == .italian)
    }
}

@Test func preservesPolishForUnclearAndEnglishMessages() {
    for text in ["", "🎉", "14:00", "OK", "Fine", "Hi", "We was on time.", Example.draft.message,
                 "Hola, ¿cómo estás?", "Thanks for the update!"] {
        #expect(MessageAction.detect(text) == .polish)
    }
}

@Test func translationUsesExplicitSourceAndHidesNotes() throws {
    for action in [MessageAction.french, .italian] {
        let source = try #require(action.source)
        let args = CodexCLI.arguments(schema: URL(fileURLWithPath: "/tmp/schema.json"), action: action)
        #expect(args.contains { $0.contains("Translate the supplied " + source) && $0.contains("English") })
        let result = Polisher.checked(Example.revision, for: Example.draft, action: action)
        #expect(result.polished == Example.revision.polished)
        #expect(result.fixes.isEmpty)
    }
    #expect(!Polisher.instructions(for: .polish).contains("Translate"))
}
