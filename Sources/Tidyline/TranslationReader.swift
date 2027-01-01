import SwiftUI

// Only the captured string crosses into the reader. It has no reference to the source field.
struct TranslationReader: View {
    let original: String
    let action: MessageAction
    let origin: ReadingOrigin
    let close: () -> Void
    @State private var result: Revision?
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                Label("Translate", systemImage: "character.bubble.fill")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.jade)
                    .frame(maxWidth: .infinity)
                Button("Done", action: close)
                    .keyboardShortcut(.cancelAction)
                    .foregroundStyle(Color.muted).padding(.trailing, 4)
            }.frame(height: 58)
            if let result {
                ResultPaper(revision: result, action: action, original: original, showOriginal: false)
                SaveHighlightButton(highlight: Highlight(text: original, origin: origin, translation: result.polished))
                    .padding(.top, 14)
            } else {
                Paper {
                    if let failure {
                        HStack {
                            Text(failure).foregroundStyle(Color.rust)
                            Spacer()
                            Button("Try again") { attempt += 1 }.buttonStyle(MainAction())
                        }
                    } else {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("Translating to English…").foregroundStyle(Color.jade)
                        }
                    }
                    Rule().padding(.vertical, 16)
                    ScrollView {
                        Text(verbatim: original).font(.system(size: 16)).lineSpacing(4)
                            .foregroundStyle(Color.muted).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding([.horizontal, .bottom], 20)
        .background(Color.canvas)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Color.ink)
        .tint(Color.jade).buttonStyle(.plain)
        .task(id: attempt) {
            failure = nil
            do {
                let translation = try await Polisher.revise(Draft(message: original), action: action)
                if !Task.isCancelled { result = translation }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}
