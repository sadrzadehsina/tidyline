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
        for (name, editor) in cases {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 550, height: 464),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: name.hasSuffix("dark") ? .darkAqua : .aqua)
            let host = NSHostingView(rootView: editor.ignoresSafeArea())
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
