import Foundation
import Testing
@testable import Tidyline

@Test func preservesUserInput() throws {
    let draft = Draft(message: "Hi “Jo”\nIt\\s \"fine\". 🐱", prompt: "Make it warm.")
    let request = try Polisher.request(for: draft, key: "sample")
    #expect(request.url?.absoluteString == "https://api.openai.com/v1/responses")
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sample")
    let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
    #expect(body["store"] as? Bool == false)
    let input = try #require(body["input"] as? String)
    #expect(try JSONDecoder().decode(Draft.self, from: Data(input.utf8)) == draft)
    let format = try #require((body["text"] as? [String: Any])?["format"] as? [String: Any])
    #expect(format["strict"] as? Bool == true)
    #expect(format["type"] as? String == "json_schema")
}

@Test func rejectsEmptyInputs() {
    #expect(throws: PolishError.blank) {
        try Polisher.request(for: Draft(message: "\t \n"), key: "sample")
    }
    #expect(throws: PolishError.credentials) {
        try Polisher.request(for: Draft(message: "Hi"), key: "")
    }
}

private func response(_ revision: Revision) throws -> Data {
    let text = String(decoding: try JSONEncoder().encode(revision), as: UTF8.self)
    return try JSONSerialization.data(withJSONObject: [
        "status": "completed",
        "output": [
            ["type": "reasoning"],
            ["type": "message", "content": [["type": "output_text", "text": text]]]
        ]
    ])
}

@Test func handlesStructuredResponse() throws {
    for revision in [Example.revision, Revision(polished: "See you tomorrow!", fixes: [])] {
        #expect(try Polisher.decode(response(revision), status: 200) == revision)
    }
}

@Test func filtersUnsupportedNotes() {
    let noise = Revision.Fix(before: "did", after: "does", why: "Wrong example")
    let result = Revision(polished: Example.revision.polished, fixes: [noise] + Example.revision.fixes)
    #expect(Polisher.checked(result, for: Example.draft) == Example.revision)
}

@Test func nonSuccess() {
    for (status, expected) in [(401, PolishError.credentials), (429, .limit), (500, .unavailable), (400, .failed)] {
        #expect(throws: expected) { try Polisher.decode(Data(), status: status) }
    }
    #expect(throws: PolishError.quota) { try Polisher.decode(Data("insufficient_quota".utf8), status: 429) }
}

@Test func invalidAndIncomplete() {
    for payload in ["{}", #"{"status":"incomplete","output":[]}"#, ""] {
        #expect(throws: PolishError.incomplete) { try Polisher.decode(Data(payload.utf8), status: 200) }
    }
    #expect(throws: PolishError.incomplete) {
        try Polisher.decode(response(Revision(polished: "  ", fixes: [])), status: 200)
    }
    let refusal = #"{"status":"completed","output":[{"content":[{"type":"refusal"}]}]}"#
    #expect(throws: PolishError.refusal) { try Polisher.decode(Data(refusal.utf8), status: 200) }
}
