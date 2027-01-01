import SwiftUI

struct Reader: View {
    @Bindable var session: ReadingSession
    @State private var showOriginal = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                Label("Explain", systemImage: "book.fill")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.jade)
                    .frame(maxWidth: .infinity)
                Button("Done") { NSApp.keyWindow?.performClose(nil) }
                    .foregroundStyle(Color.muted).padding(.trailing, 4)
            }.frame(height: 58)
            Paper {
                Button { session.inspecting.toggle() } label: {
                    HStack {
                        Image(systemName: session.displayedSupport?.match.source.isBook == true ? "books.vertical" : "doc.text")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: session.displayedContext?.title ?? "Selection only").lineLimit(1)
                            if let support = session.displayedSupport {
                                Text(verbatim: support.match.label).font(.caption).lineLimit(1)
                            } else if session.stale {
                                Text("Passage not found. Refresh or change source.").font(.caption)
                            } else if !session.matches.isEmpty {
                                Text("Choose a matching passage").font(.caption)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.down")
                    }.contentShape(Rectangle()).foregroundStyle(Color.jade)
                }
                .popover(isPresented: $session.inspecting, arrowEdge: .bottom) {
                    SourceInspector(session: session)
                }.padding(.bottom, 14)
                HStack {
                    Button { showOriginal.toggle() } label: {
                        HStack(spacing: 7) {
                            Image(systemName: showOriginal || session.page == nil ? "chevron.down" : "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Original text").fontWeight(.semibold)
                        }.foregroundStyle(Color.muted)
                    }.accessibilityValue(showOriginal || session.page == nil ? "Expanded" : "Collapsed")
                    .disabled(session.page == nil)
                    Spacer()
                    SaveHighlightButton(highlight: session.highlight).disabled(session.pending != nil)
                }
                Rule().padding(.vertical, 14)
                ScrollViewReader { proxy in
                    content
                        .onChange(of: showOriginal) {
                            if showOriginal { proxy.scrollTo("top", anchor: .top) }
                        }
                        .onChange(of: session.page) { old, new in
                            showOriginal = false
                            let exampleOnly = old?.meaning == new?.meaning && old?.example != new?.example
                            proxy.scrollTo(exampleOnly ? "example" : "top", anchor: .top)
                        }
                }
                if session.page != nil {
                    Rule().padding(.vertical, 14)
                    actions
                }
            }
            if let failure = session.failure {
                Text(failure).foregroundStyle(Color.rust).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
            }
            footer.padding(.top, 14)
        }
        .padding([.horizontal, .bottom], 20)
        .background(Color.canvas)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Color.ink)
        .tint(Color.jade).buttonStyle(.plain)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if showOriginal || session.page == nil {
                    Text(verbatim: session.passage)
                        .font(.system(size: 16)).foregroundStyle(Color.muted).lineSpacing(4)
                    if session.page != nil { Rule() }
                }
                if let page = session.page {
                    if let question = session.currentQuestion {
                        Text(verbatim: question).font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.jade)
                    }
                    section(session.currentQuestion == nil ? "In simple English" : "Answer", page.meaning)
                    if !page.example.isEmpty { section("For example", page.example).id("example") }
                    if let purpose = page.purpose {
                        DisclosureGroup("Why the author mentions this") {
                            Text(verbatim: purpose).font(.system(size: 16)).lineSpacing(3).padding(.top, 6)
                        }
                    }
                    if !page.takeaway.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Main idea").fontWeight(.semibold).foregroundStyle(Color.jade)
                            Text(verbatim: page.takeaway).font(.system(size: 16)).lineSpacing(3)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.mint, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled).id("top")
        }
    }

    private var actions: some View {
        HStack(spacing: 18) {
            if session.currentQuestion != nil {
                Button { session.back() } label: { Label("Back", systemImage: "chevron.left") }
                    .help("Back to the explanation")
                Spacer()
            }
            Button { session.submit(.easier) } label: { Label("Make it easier", systemImage: "textformat.size.smaller") }
            Button { session.submit(.example) } label: {
                Label(session.page?.example.isEmpty == true ? "Give an example" : "Another example",
                      systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .foregroundStyle(Color.jade).disabled(session.pending != nil)
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).fontWeight(.semibold).foregroundStyle(Color.jade)
            Text(verbatim: text).font(.system(size: 17)).lineSpacing(4)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let pending = session.pending {
                ProgressView().controlSize(.small)
                Text(status(pending)).foregroundStyle(Color.muted)
                Spacer()
                Button("Cancel") { session.cancel() }
            } else if session.page == nil {
                Spacer()
                Button("Explain") { session.submit(.explain) }.buttonStyle(MainAction())
            } else {
                TextField("Ask about this passage…", text: $session.question)
                    .textFieldStyle(.plain).font(.system(size: 16))
                    .onSubmit { session.submit(.ask) }
                    .padding(.horizontal, 14).frame(height: 40)
                    .background(Color.paper, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.hairline))
                Button("Ask") { session.submit(.ask) }.buttonStyle(MainAction())
                    .disabled(session.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.frame(height: 40)
    }

    private func status(_ action: ReadingRequest.Action) -> String {
        switch action {
        case .explain: "Explaining the passage…"
        case .easier: "Making it easier…"
        case .example: "Finding another example…"
        case .ask: "Answering your question…"
        }
    }
}
