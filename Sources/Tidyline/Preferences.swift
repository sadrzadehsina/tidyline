import SwiftUI

struct Preferences: View {
    @Environment(\.dismiss) private var dismiss
    @State private var connected = false
    @State private var problem: String?
    @State private var check = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Codex", systemImage: "bolt.horizontal.circle").font(.title2.bold())
            if connected {
                Label("Signed in with ChatGPT", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.jade)
            } else if let problem {
                Text(problem).foregroundStyle(Color.rust).textSelection(.enabled)
            } else {
                Text("Checking sign-in…")
            }
            Text("Language detection runs on your Mac. Polish and Translate send your message and prompt to Codex. Each edit uses your Codex allowance. Tidyline keeps no message history.")
                .font(.body).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Link("Codex setup ↗", destination: URL(string: "https://developers.openai.com/codex/cli/")!)
                    .foregroundStyle(Color.jade)
                Spacer()
                Button("Check again") { check += 1 }
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(MainAction())
            }
        }
        .buttonStyle(.plain).font(.system(size: 14, weight: .medium))
        .padding(24).frame(width: 420).foregroundStyle(Color.ink).background(Color.canvas)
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
}
