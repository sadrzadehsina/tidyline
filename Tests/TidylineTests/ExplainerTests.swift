import Foundation
import Testing
@testable import Tidyline

private let passage = "A correlation alone does not establish causation."
private let reading = Explanation(meaning: "Things can happen together even if one does not cause the other.",
                                  example: "People swim and eat ice cream on hot days.",
                                  takeaway: "A link does not prove a cause.")
private let simpler = Explanation(meaning: "Two things can happen together by chance.",
                                  example: "Your phone may ring when you sneeze.",
                                  takeaway: "One may not cause the other.")

@Test @MainActor func actionsStayWithPassage() async {
    let session = ReadingSession(passage: passage, focus: "Explain the term") { request in
        #expect(request.passage == passage)
        #expect(request.focus == "Explain the term")
        switch request.action {
        case .explain:
            #expect(request.current == nil)
            return reading
        case .easier:
            #expect(request.current == reading)
            return simpler
        case .example:
            #expect(request.current == simpler)
            #expect(request.recentExamples == [reading.example])
            return Explanation(meaning: "Ignore", example: "A bird sings as your alarm rings.", takeaway: "Ignore")
        case .ask:
            Issue.record("Unexpected question")
            return reading
        }
    }
    #expect(session.submit(.easier) == nil)
    await session.submit(.explain)?.value
    #expect(session.page == reading)
    #expect(session.submit(.explain) == nil)
    await session.submit(.easier)?.value
    #expect(session.page == simpler)
    await session.submit(.example)?.value
    #expect(session.page?.example == "A bird sings as your alarm rings.")
    #expect(session.page?.meaning == simpler.meaning)
    #expect(session.page?.takeaway == simpler.takeaway)
}

@Test @MainActor func followUpKeepsOnlyCurrentAnswerAndReturnsToReading() async {
    let answer = Explanation(meaning: "A link.", example: "", takeaway: "")
    let session = ReadingSession(passage: passage, reading: reading) { request in
        #expect(request.passage == passage)
        if request.current == reading {
            #expect(request.question == "What is a correlation?")
            #expect(request.currentQuestion == nil)
            return answer
        }
        #expect(request.current == answer)
        #expect(request.currentQuestion == "What is a correlation?")
        #expect(request.question == "What does that mean?")
        return simpler
    }
    session.question = "  "
    #expect(session.submit(.ask) == nil)
    session.question = " What is a correlation? "
    await session.submit(.ask)?.value
    #expect(session.page == answer)
    #expect(session.question.isEmpty)
    session.question = "What does that mean?"
    await session.submit(.ask)?.value
    #expect(session.currentQuestion == "What does that mean?")
    #expect(session.page?.meaning == simpler.meaning)
    #expect(session.page?.takeaway == "")
    session.back()
    #expect(session.page == reading)
    #expect(session.currentQuestion == nil)
}

@Test @MainActor func failureKeepsQuestionAndReading() async {
    let session = ReadingSession(passage: passage, reading: reading) { _ in
        Explanation(meaning: " ", example: "", takeaway: "")
    }
    session.question = "Why?"
    await session.submit(.ask)?.value
    #expect(session.failure != nil)
    #expect(session.question == "Why?")
    #expect(session.currentQuestion == nil)
    #expect(session.page == reading)
    #expect(session.pending == nil)
    await session.submit(.example)?.value
    #expect(session.failure != nil)
    #expect(session.page == reading)
}

@Test @MainActor func cancellationAllowsRetryAndIgnoresOldResults() async {
    let session = ReadingSession(passage: passage, reading: reading) { request in
        if request.action == .easier {
            try? await Task.sleep(for: .seconds(2))
            return simpler
        }
        return Explanation(meaning: "", example: "Another example", takeaway: "")
    }
    let task = session.submit(.easier)
    #expect(session.submit(.example) == nil)
    await Task.yield()
    session.cancel()
    await session.submit(.example)?.value
    await task?.value
    #expect(session.page?.meaning == reading.meaning)
    #expect(session.page?.example == "Another example")
    #expect(session.failure == nil)
    #expect(session.pending == nil)
}

@Test func readingHasItsOwnRestrictedResponse() throws {
    let schema = try #require(try JSONSerialization.jsonObject(with: Explainer.schema()) as? [String: Any])
    #expect(schema["required"] as? [String] == ["meaning", "example", "takeaway"])
    #expect(schema["additionalProperties"] as? Bool == false)
    let args = CodexCLI.arguments(schema: URL(fileURLWithPath: "/tmp/example"), instructions: Explainer.instructions)
    let index = try #require(args.firstIndex(of: "--web-search"))
    #expect(args[index + 1] == "disabled")
    #expect(args.contains("--ephemeral"))
    #expect(args.contains { $0.contains(Explainer.instructions) })
    let request = ReadingRequest(passage: passage, focus: "", current: nil, currentQuestion: nil,
                                 action: .explain, question: nil)
    for result in [Explanation(meaning: "Hi", example: " ", takeaway: "OK"),
                   Explanation(meaning: "Hi", example: "OK", takeaway: "")] {
        #expect(throws: PolishError.incomplete) { try Explainer.checked(result, for: request) }
    }
}

@Test @MainActor func duplicateExampleLeavesCurrentPageAlone() async {
    let session = ReadingSession(passage: passage, reading: reading) { request in
        request.action == .easier ? simpler : reading
    }
    await session.submit(.easier)?.value
    await session.submit(.example)?.value
    #expect(session.failure != nil)
    #expect(session.page == simpler)
}
