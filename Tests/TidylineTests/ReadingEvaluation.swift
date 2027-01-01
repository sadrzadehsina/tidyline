import Foundation
import Testing
@testable import Tidyline

// Optional live comparison. Only these synthetic fixtures go to the signed-in CLI.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TIDYLINE_EVALUATE"] == "1"))
func compareExplanations() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let library = ReadingLibrary(directory: directory)
    let cases = [
        ("Museum", "The curators locked the gallery during the storm.", "They opened it again."),
        ("Roads", "Crews closed the bridge for repairs.", "They opened it again."),
        ("Bottleneck", "Only one baker can use our small oven at a time.", "It is the neck of the bottle."),
        ("Duration", "Here duration measures how sensitive a bond’s price is to interest rates, in years.",
         "Its duration fell to three years."),
        ("Trial", "Volunteers chose whether to exercise. The active group slept longer.",
         "This alone cannot show that it worked.")
    ]
    var baselines: [String: Explanation] = [:]
    for (title, background, passage) in cases {
        let saved = try await library.save(ReadingDocument(title: title, sections: [
            .init(paragraphs: [background, passage])
        ]))
        var request = ReadingRequest(passage: passage, focus: "", current: nil, currentQuestion: nil,
                                     action: .explain, question: nil)
        if baselines[passage] == nil {
            baselines[passage] = try Explainer.checked(await Explainer.run(request), for: request)
        }
        let lookup = try await library.lookup(passage, chosen: saved)
        request.context = try #require(lookup.support?.context)
        let result = try Explainer.checked(await Explainer.run(request), for: request)
        print("Evaluation", title, baselines[passage]!, result)
    }
}
