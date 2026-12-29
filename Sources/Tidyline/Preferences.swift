import SwiftUI

struct Preferences: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var saved = false
    @State private var problem: String?
    @State private var confirm = false
    private var cleanKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("OpenAI API key", systemImage: "key").font(.title2.bold())
            Text("Tidyline saves your key in your Mac’s Keychain. When you choose Polish, your message and prompt go to OpenAI. API usage is billed separately from ChatGPT.")
                .font(.body).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            SecureField(saved ? "Key saved • Paste a new key to replace it" : "Paste your key here", text: $key)
                .textFieldStyle(.plain).padding(12).background(Color.paper, in: RoundedRectangle(cornerRadius: 8))
            Link("Get an API key ↗", destination: URL(string: "https://platform.openai.com/api-keys")!)
                .foregroundStyle(Color.jade)
            if let problem { Text(problem).foregroundStyle(Color.rust) }
            HStack(spacing: 16) {
                if saved {
                    Button("Remove key") { confirm = true }.foregroundStyle(Color.rust)
                        .confirmationDialog("Remove the saved API key?", isPresented: $confirm) {
                            Button("Remove", role: .destructive) { attempt { try Keychain.remove(); dismiss() } }
                        }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { attempt { try Keychain.save(cleanKey); dismiss() } }
                    .keyboardShortcut(.defaultAction).buttonStyle(MainAction())
                    .disabled(cleanKey.isEmpty || cleanKey.contains(where: \.isWhitespace))
            }
        }
        .buttonStyle(.plain).font(.system(size: 14, weight: .medium))
        .padding(24).frame(width: 420).foregroundStyle(Color.ink).background(Color.canvas)
        .onAppear { attempt { saved = try Keychain.read() != nil } }
    }

    private func attempt(_ perform: () throws -> Void) {
        do { try perform() } catch { problem = error.localizedDescription }
    }
}
