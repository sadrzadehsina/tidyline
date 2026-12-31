import SwiftUI

struct Preferences: View {
    private let actions = QuickActions.shared
    @State private var connected = false
    @State private var problem: String?
    @State private var check = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            shortcutSettings
            Rule()
            Label("Codex", systemImage: "bolt.horizontal.circle").font(.title2.bold())
            if connected {
                Label("Signed in with ChatGPT", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.jade)
            } else if let problem {
                Text(problem).foregroundStyle(Color.rust).textSelection(.enabled)
            } else {
                Text("Checking sign-in…")
            }
            Text("Each request uses your Codex allowance. Explain sends the passage, optional prompt, current explanation and question to Codex. Closing the reader clears its session.")
                .font(.body).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Link("Codex setup ↗", destination: URL(string: "https://developers.openai.com/codex/cli/")!)
                    .foregroundStyle(Color.jade)
                Spacer()
                Button("Check again") {
                    actions.refreshPermission()
                    check += 1
                }
                Button("Done") { NSApp.keyWindow?.close() }.keyboardShortcut(.defaultAction).buttonStyle(MainAction())
            }
        }
        .buttonStyle(.plain).font(.system(size: 14, weight: .medium))
        .padding(24).frame(width: 460).foregroundStyle(Color.ink).background(Color.canvas)
        .onAppear { actions.refreshPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            actions.refreshPermission()
        }
        .task(id: check) {
            connected = false
            problem = nil
            do {
                try await CodexCLI.installed().checkLogin()
                if !Task.isCancelled { connected = true }
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    @ViewBuilder private var shortcutSettings: some View {
        Label("Global shortcuts", systemImage: "keyboard").font(.title2.bold())
        Text("Polish and Translate send the selection to Codex and replace it in place. Review opens a draft. Explain reads selected text in a separate window and leaves the original alone.")
            .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
        Picker("Shortcut set", selection: Binding(get: { actions.shortcuts }, set: { actions.configure($0) })) {
            ForEach(ShortcutSet.allCases, id: \.self) { set in
                Text(set.rawValue).tag(set)
            }
        }.pickerStyle(.menu)
        if let problem = actions.problem {
            Text(problem).foregroundStyle(Color.rust)
        } else if actions.shortcuts != .off {
            VStack(spacing: 9) {
                ForEach(QuickAction.allCases, id: \.self) { action in
                    HStack {
                        Text(action.title)
                        Spacer()
                        Text(actions.shortcuts.binding(for: action)?.label ?? "")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.jade)
                    }
                }
            }.padding(14).background(Color.paper, in: RoundedRectangle(cornerRadius: 12))
            if actions.trusted {
                Label("Accessibility allowed", systemImage: "checkmark.circle.fill").foregroundStyle(Color.jade)
            } else {
                HStack(spacing: 16) {
                    Button("Allow Accessibility…") { actions.requestPermission() }
                        .buttonStyle(MainAction())
                    Button("Show app in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }.foregroundStyle(Color.jade)
                }
                Text("Turn on Tidyline in Privacy & Security → Accessibility. Already on? Remove the old entry with −, then drag this app from Finder into the list and turn it on.")
                    .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
