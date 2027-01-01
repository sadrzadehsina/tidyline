import SwiftUI

struct Editor: View {
    @State var draft = Draft()
    @State var revision: Revision?
    @State private var override: MessageAction?
    @Environment(\.controlActiveState) private var activity
    @State private var failure: String?
    @State private var work: Task<Void, Never>?
    @State private var copied = false
    @FocusState private var writing: Bool

    var body: some View {
        let action = override ?? MessageAction.detect(draft.message)
        VStack(spacing: 0) {
            header
            if let revision { ResultPaper(revision: revision, action: action, original: draft.message) }
            else { composer.disabled(work != nil) }
            if let failure {
                Text(failure).foregroundStyle(Color.rust).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
            }
            actions(for: action).padding(.top, 16)
        }
        .padding([.horizontal, .bottom], 20)
        .background(Color.canvas)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Color.ink)
        .tint(Color.jade)
        .buttonStyle(.plain)
        .onReceive(NotificationCenter.default.publisher(for: .newDraft)) { _ in
            if work == nil, activity == .key { reset() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .editDraft)) { _ in
            if revision != nil, activity == .key { edit() }
        }
        .task { await Task.yield(); writing = revision == nil }
        .onDisappear { work?.cancel(); work = nil }
        .onChange(of: draft) {
            failure = nil
            if draft.isBlank { override = nil }
        }
        .onChange(of: override) { failure = nil }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
        }
    }

    private var header: some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: 7) {
                Image.tidylineLogo
                Text("Tidyline").font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 14) {
                Button { KnowledgeWindow.show() } label: { Image(systemName: "magnifyingglass") }
                    .help("Personal Knowledge Search (⌘K)").accessibilityLabel("Personal Knowledge Search")
                if revision != nil || draft != Draft() {
                    Button { reset() } label: { Image(systemName: "square.and.pencil") }
                        .help("New message (⇧⌘↩)")
                        .accessibilityLabel("New message")
                }
                SettingsLink { Image(systemName: "gearshape") }
                    .help("Settings (⌘,)").accessibilityLabel("Settings")
            }
            .font(.system(size: 16)).foregroundStyle(Color.muted)
            .padding(.trailing, 4).disabled(work != nil)
        }.frame(height: 58)
    }

    private var composer: some View {
        Paper {
            HStack {
                Text("Your message").fontWeight(.semibold)
                Spacer()
                Button {
                    if let value = NSPasteboard.general.string(forType: .string), !value.isEmpty {
                        override = nil
                        draft.message = value
                        writing = true
                    } else { failure = "Copy some text first, then choose Paste." }
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.jade)
                }.help("Replace the message with clipboard text")
            }
            ZStack(alignment: .topLeading) {
                if draft.message.isEmpty {
                    Text("Paste or type your message here…")
                        .foregroundStyle(Color.muted.opacity(0.85)).allowsHitTesting(false)
                }
                TextEditor(text: $draft.message)
                    .scrollContentBackground(.hidden).focused($writing)
                    .padding(.horizontal, -5)
                    .accessibilityLabel("Your message")
                    .autocorrectionDisabled()
            }
            .font(.system(size: 17)).lineSpacing(4).padding(.vertical, 16)
            Rule()
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "slider.horizontal.3").foregroundStyle(Color.jade)
                Text("Prompt").fontWeight(.semibold)
                TextField("Optional, e.g. make it friendlier", text: $draft.prompt, axis: .vertical)
                    .font(.system(size: 14)).textFieldStyle(.plain).lineLimit(1...3)
                    .padding(.leading, 4).accessibilityLabel("Optional editing prompt")
            }.padding(.top, 18).padding(.bottom, 2)
        }
    }

    private func actionMenu(_ action: MessageAction) -> some View {
        let count = draft.message.split(whereSeparator: { $0.isWhitespace }).count
        let words = count == 1 ? "1 word" : "\(count) words"
        return Menu {
            Picker("Message action", selection: $override) {
                Text("Detect automatically").tag(nil as MessageAction?)
                ForEach(MessageAction.allCases, id: \.self) { choice in
                    Text(choice.rawValue).tag(Optional(choice))
                }
            }.pickerStyle(.inline)
        } label: {
            Text(action == .polish && override == nil ? words : action.rawValue)
        }
        .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
        .tint(action == .polish && override == nil ? Color.muted : Color.jade)
        .accessibilityLabel("Message action, \(action.rawValue)")
        .help("Choose Polish or Translate • \(words)")
    }

    private func actions(for action: MessageAction) -> some View {
        let translating = action != .polish
        return HStack {
            if let revision {
                Button { edit() } label: { Label("Edit original", systemImage: "chevron.left") }
                    .help("Edit original (⌘[)")
                Spacer()
                Button {
                    let board = NSPasteboard.general
                    board.clearContents()
                    copied = board.setString(revision.polished, forType: .string)
                    if !copied { failure = "Couldn’t copy. Select the message and press ⌘C." }
                } label: {
                    Label(copied ? "Copied" : (translating ? "Copy English" : "Copy message"), systemImage: copied ? "checkmark" : "doc.on.doc")
                }.buttonStyle(MainAction()).keyboardShortcut(.return, modifiers: .command)
            } else if let work {
                ProgressView().controlSize(.small)
                Text(translating ? "Translating…" : "Polishing…")
                Spacer()
                Button("Cancel") {
                    work.cancel()
                    self.work = nil
                }.keyboardShortcut(.cancelAction)
            } else {
                if draft == Draft() {
                    Button {
                        draft = Example.draft
                        revision = Example.revision
                    } label: { Label("Try an example", systemImage: "sparkles") }
                    .foregroundStyle(Color.jade).help("See an example offline")
                } else {
                    actionMenu(action).disabled(draft.isBlank)
                }
                Spacer()
                Button {
                    PassageWindow.explain(draft.message, focus: draft.prompt)
                } label: {
                    Label("Explain", systemImage: "book")
                        .foregroundStyle(Color.jade)
                }
                .help("Explain this text in easy English in a separate window")
                .disabled(draft.isBlank).opacity(draft.isBlank ? 0.5 : 1)
                .padding(.trailing, 8)
                Button { submit(action) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: translating ? "character.bubble" : "sparkles")
                        Text(translating ? "Translate" : "Polish")
                        Text("⌘↩").font(.system(size: 12)).opacity(0.8).padding(.leading, 5)
                    }
                }.buttonStyle(MainAction()).keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.isBlank)
            }
        }.frame(height: 40).foregroundStyle(Color.muted).padding(.leading, 4)
    }

    private func edit() {
        revision = nil
        copied = false
        failure = nil
        writing = true
    }

    private func reset() {
        override = nil
        draft = Draft()
        edit()
    }

    private func submit(_ action: MessageAction) {
        guard work == nil, !draft.isBlank else { return }
        failure = nil
        work = Task { @MainActor in
            defer { if !Task.isCancelled { work = nil } }
            do {
                let reply = try await Polisher.revise(draft, action: action)
                if !Task.isCancelled { revision = reply }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}

struct ResultPaper: View {
    let revision: Revision
    let action: MessageAction
    let original: String
    @State private var showOriginal: Bool

    init(revision: Revision, action: MessageAction, original: String, showOriginal: Bool = true) {
        self.revision = revision
        self.action = action
        self.original = original
        _showOriginal = State(initialValue: showOriginal)
    }

    var body: some View {
        Paper {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Label(action == .polish ? "Polished message" : "English translation", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.jade).fontWeight(.semibold)
                    Text(verbatim: revision.polished)
                        .font(.system(size: 17)).lineSpacing(4).padding(.top, 12)
                    Rule().padding(.vertical, 18)
                    if action != .polish {
                        Button { showOriginal.toggle() } label: {
                            HStack(spacing: 7) {
                                Text(action.source.map { "\($0) original" } ?? "Original").fontWeight(.semibold)
                                Image(systemName: showOriginal ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                            }.foregroundStyle(Color.muted)
                        }
                        .accessibilityValue(showOriginal ? "Expanded" : "Collapsed")
                        if showOriginal {
                            Text(verbatim: original).font(.system(size: 15)).foregroundStyle(Color.muted)
                                .lineSpacing(4).padding(.top, 12)
                        }
                    } else {
                        grammarNotes
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private var grammarNotes: some View {
        Text("Grammar notes").fontWeight(.semibold)
        if revision.fixes.isEmpty {
            Text("No grammar mistakes to highlight.").foregroundStyle(Color.muted)
                .font(.system(size: 14)).padding(.top, 12)
        }
        ForEach(revision.fixes.indices, id: \.self) { i in
            let fix = revision.fixes[i]
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: fix.before).strikethrough().foregroundStyle(Color.rust)
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(Color.muted)
                    Text(verbatim: fix.after).fontWeight(.semibold).foregroundStyle(Color.jade)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.mint, in: RoundedRectangle(cornerRadius: 5))
                }
                Text(verbatim: fix.why).font(.system(size: 14)).foregroundStyle(Color.muted)
            }.padding(.top, 13)
        }
    }
}
