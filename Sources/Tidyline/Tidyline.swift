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
                Divider()
                Button("Personal Knowledge Search…") { KnowledgeWindow.show() }.keyboardShortcut("k")
            }
        }
        Settings { Preferences() }
        MenuBarExtra {
            TidylineMenu()
        } label: {
            Image.tidylineMark.accessibilityLabel("Tidyline")
        }
    }
}

extension Image {
    // Bare SwiftPM executables run without the app bundle's generated images.
    static var tidylineLogo: Image {
        NSImage(named: "TidylineLogo").map(Image.init(nsImage:)) ?? Image(systemName: "t.square.fill")
    }

    static var tidylineMark: Image {
        NSImage(named: "TidylineMarkTemplate").map(Image.init(nsImage:)) ?? Image(systemName: "t.square.fill")
    }
}

private struct TidylineMenu: View {
    @Environment(\.openWindow) private var openWindow
    private let actions = QuickActions.shared

    var body: some View {
        Button("Open Tidyline") {
            openWindow(id: "editor")
            NSApp.activate()
        }
        Button("Reading Library…") { LibraryWindow.show() }
        Button("Personal Knowledge Search…") { KnowledgeWindow.show() }
        if actions.canCancel {
            Button("Cancel Quick Edit") { actions.cancel() }
        }
        Divider()
        if actions.shortcuts == .off {
            Text("Enable shortcuts in Settings")
        } else if let problem = actions.problem {
            Text(problem)
        } else {
            ForEach(QuickAction.allCases.filter { $0 != .cancel }, id: \.self) { action in
                Text("\(action.title)    \(actions.shortcuts.binding(for: action)?.label ?? "")")
            }
        }
        Divider()
        SettingsLink { Text("Settings…") }.keyboardShortcut(",")
        Button("Quit Tidyline") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

extension Notification.Name {
    static let newDraft = Notification.Name("TidylineNew")
    static let editDraft = Notification.Name("TidylineEdit")
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        #if DEBUG
        if CommandLine.arguments.contains("--design-book") { makeScreens(); return }
        #endif
        try? ChromeConnection.start()
        QuickActions.shared.configure(QuickActions.shared.shortcuts)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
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
