import SwiftUI

@main
struct Tidyline: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate

    var body: some Scene {
        Window("Tidyline", id: "editor") {
            Editor()
                .frame(minWidth: 460, minHeight: 430)
                .ignoresSafeArea()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 550, height: 464)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Message") { NotificationCenter.default.post(name: .newDraft, object: nil) }
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                Button("Edit Original") { NotificationCenter.default.post(name: .editDraft, object: nil) }
                    .keyboardShortcut("[")
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { NotificationCenter.default.post(name: .settings, object: nil) }
                    .keyboardShortcut(",")
            }
        }
    }
}

extension Notification.Name {
    static let newDraft = Notification.Name("TidylineNew")
    static let editDraft = Notification.Name("TidylineEdit")
    static let settings = Notification.Name("TidylineSettings")
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        #if DEBUG
        if CommandLine.arguments.contains("--design-book") { makeScreens() }
        #endif
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

enum Example {
    static let draft = Draft(
        message: "Hey Jo, I just send you the updated slides.\nDoes the new dates work for you?",
        prompt: "Keep it friendly and short."
    )
    static let revision = Revision(
        polished: "Hey Jo, I just sent you the updated slides.\nDo the new dates work for you?",
        fixes: [
            .init(before: "send", after: "sent", why: "Use “sent” because you already did it."),
            .init(before: "Does", after: "Do", why: "Use “do” with more than one date.")
        ]
    )
}
