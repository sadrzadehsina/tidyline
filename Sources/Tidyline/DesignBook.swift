#if DEBUG
import SwiftUI

// Render the same SwiftUI views using sample text, without reading the clipboard or calling Codex.
@MainActor
func makeScreens() {
    Task { @MainActor in
        let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appending(path: "tmp/pdfs")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let sample = Example.draft
        let french = Draft(message: "Salut Léa, j’arrive dans dix minutes.\nTu veux que je te prenne un café en chemin ?",
                           prompt: "Keep it casual.")
        let english = Revision(polished: "Hey Léa, I’ll be there in ten minutes.\nWant me to grab you a coffee on the way?", fixes: [])
        let cases = [
            ("translate", Editor(draft: french)),
            ("translation-dark", Editor(draft: french, revision: english)),
            ("italian", Editor(draft: Draft(message: "Ciao Luca, arrivo tra dieci minuti.\nVuoi che ti prenda un caffè per strada?"))),
            ("empty", Editor()),
            ("draft", Editor(draft: sample)),
            ("result", Editor(draft: sample, revision: Example.revision)),
            ("dark", Editor(draft: sample, revision: Example.revision)),
            ("clean", Editor(draft: Draft(message: "See you at 10!"),
                             revision: Revision(polished: "See you at 10!", fixes: []))),
            ("long", Editor(draft: sample, revision: Revision(
                polished: String(repeating: Example.revision.polished + "\n\n", count: 7),
                fixes: Example.revision.fixes)))
        ]
        let source = ReadingSource(id: "sample", kind: .article, title: "Economics in the kitchen",
                                   author: "", identity: "paste:sample", date: Date(), enabled: true,
                                   entireBook: false, revision: "sample")
        let match = PassageMatch(source: source, position: 1, end: 1, word: 0,
                                 heading: "Diminishing returns", location: "¶ 2")
        let context = SourceContext(title: source.title, heading: match.heading, location: match.location,
                                    spoilerFree: false, excerpts: [.init(location: "¶ 1", text: "How many cooks fit in a small kitchen?")])
        let reading = ReadingSession(
            passage: "The law of diminishing returns states that as additional units of a variable input are applied to a fixed input, the marginal output of each additional unit will eventually decline.",
            reading: Explanation(
                meaning: "When people share a small space, each new person may help less than the one before.",
                example: "One cook makes 10 pizzas an hour. A second cook adds 8 pizzas. A third adds only 4.",
                takeaway: "Each extra person adds less.",
                purpose: "This explains why adding more cooks may help less in a small kitchen."
            ), support: ReadingSupport(match: match, context: context)
        )
        let highlight = ReadingSource(id: "example", kind: .highlight, title: "Lessons from a bakery",
                                      author: "", identity: "highlight:example", date: source.date,
                                      enabled: true, entireBook: false, revision: "example")
        let search = KnowledgeView(question: "Why do extra cooks help less?", hits: [
            KnowledgeHit(id: 1, source: source, location: "Diminishing returns · ¶ 2",
                         text: "When the kitchen gets crowded, extra cooks spend more time waiting for space."),
            KnowledgeHit(id: 2, source: highlight, location: "Original text · ¶ 1",
                         text: "At the bakery, even three cooks had to share a single oven.")
        ], answer: KnowledgeAnswer(points: [
            .init(text: "Extra cooks have to wait for the same space or equipment. A second pair of hands can’t make a single oven bake faster.", citations: [1, 2])
        ]))
        let readers = ["explain", "explain-dark"].map { ($0, AnyView(Reader(session: reading))) }
            + [("knowledge", AnyView(search)), ("knowledge-empty-dark", AnyView(KnowledgeView())),
               ("knowledge-no-results", AnyView(KnowledgeView(question: "Saffron", hits: [], answer: .init(points: []))))]
        for (name, editor) in cases.map({ ($0.0, AnyView($0.1)) }) + readers {
            let isSearch = name.hasPrefix("knowledge")
            let size = name == "knowledge-no-results" ? NSSize(width: 540, height: 450)
                : isSearch ? NSSize(width: 660, height: 630)
                : NSSize(width: 550, height: name.hasPrefix("explain") ? 630 : 464)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "Personal Knowledge Search"
            window.titleVisibility = isSearch ? .visible : .hidden
            window.titlebarAppearsTransparent = !isSearch
            window.appearance = NSAppearance(named: name.hasSuffix("dark") ? .darkAqua : .aqua)
            let host = NSHostingView(rootView: editor.ignoresSafeArea(edges: isSearch ? [] : .all))
            window.contentView = host
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(260))
            let frame = host.superview!
            let bounds = frame.bounds
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width) * 2,
                pixelsHigh: Int(bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = bounds.size
            frame.cacheDisplay(in: bounds, to: rep)
            try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name + ".png"))
            window.close()
        }
        NSApp.terminate(nil)
    }
}
#endif
