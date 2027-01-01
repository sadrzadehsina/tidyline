import SwiftUI
import Carbon.HIToolbox

@MainActor @Observable
final class QuickActions {
    static let shared = QuickActions()
    private let hotKeys = HotKeys()
    private let terminalCopies = TerminalCopies()
    private let indicator = Indicator()
    private var work: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private(set) var problem: String?
    private(set) var trusted = AXIsProcessTrusted()
    private(set) var shortcuts = ShortcutSet(rawValue: UserDefaults.standard.string(forKey: "shortcuts") ?? "") ?? .off
    private(set) var canCancel = false

    func configure(_ set: ShortcutSet) {
        cancel()
        shortcuts = set
        UserDefaults.standard.set(set.rawValue, forKey: "shortcuts")
        problem = hotKeys.configure(set)
        terminalCopies.enable(set != .off && problem == nil)
    }

    func refreshPermission() { trusted = AXIsProcessTrusted() }

    func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        trusted = AXIsProcessTrustedWithOptions(options)
    }

    func perform(_ action: QuickAction) {
        if action == .cancel { cancel(); return }
        guard work == nil, shortcuts != .off, problem == nil else { return }
        if action == .search { KnowledgeWindow.show(); return }
        refreshPermission()
        guard trusted else {
            // Only prompt from Settings. An old build may already appear enabled.
            indicator.show("This copy of Tidyline needs Accessibility access. Open Tidyline Settings (⌘,) for help.")
            return
        }

        let stamp = InputStamp()
        let escape = hotKeys.register(.cancel, in: shortcuts)
        canCancel = true
        let status = switch action {
        case .polish: "Polishing…"
        default: "Reading selection…"
        }
        indicator.show(status, hint: escape ? "Esc to cancel" : "Cancel in menu bar")
        work = Task {
            defer {
                watching?.cancel()
                watching = nil
                finishCancellation()
                work = nil
            }
            do {
                let field = try FocusedField(action: action)
                let target = try terminalCopies.target(for: field)
                let selection = try Selection(target: target) { stamp != InputStamp() }
                let original = try await selection.read()
                try Task.checkCancellation()
                switch action.destination(for: original) {
                case .translation(let language):
                    indicator.hide()
                    PassageWindow.translate(original, action: language, source: NSWorkspace.shared.frontmostApplication,
                                            origin: field.selectionOrigin())
                    return
                case .save:
                    let highlight = Highlight(text: original, origin: field.selectionOrigin())
                    guard stamp == InputStamp() else { throw SelectionError.changed }
                    try await ReadingLibrary.shared.saveHighlight(highlight)
                    NotificationCenter.default.post(name: LibraryWindow.changed, object: nil)
                    indicator.show("Highlight saved to Reading Library.")
                    return
                case .explanation:
                    let origin = await field.readingOrigin(for: original)
                    try Task.checkCancellation()
                    guard stamp == InputStamp() else { throw SelectionError.changed }
                    indicator.hide()
                    PassageWindow.explain(original, source: NSWorkspace.shared.frontmostApplication, origin: origin)
                    return
                case .review:
                    indicator.hide()
                    PassageWindow.review(original)
                    return
                case .cancel, .search: return
                case .polishInPlace: break
                }
                watching = Task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(150))
                        guard !Task.isCancelled else { return }
                        if stamp != InputStamp() {
                            cancel("Selection changed. Nothing was replaced.")
                            return
                        }
                    }
                }
                let revision = try await Polisher.revise(Draft(message: original), action: .polish)
                try Task.checkCancellation()
                watching?.cancel()
                let result = SelectionState.preservingSpacing(of: original, in: revision.polished)
                try await selection.replace(original, with: result) {
                    finishCancellation()
                    indicator.hide()
                }
                indicator.hide()
                if original == result { indicator.show("No changes needed.") }
            } catch {
                if !Task.isCancelled { indicator.show(error.localizedDescription) }
            }
        }
    }

    private func finishCancellation() {
        hotKeys.unregister(.cancel)
        canCancel = false
    }

    func cancel(_ message: String = "Cancelled") {
        guard canCancel else { return }
        work?.cancel()
        watching?.cancel()
        finishCancellation()
        indicator.show(message)
    }
}

// A nonactivating panel keeps the insertion point in the originating app.
@MainActor
private final class Indicator {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private var dismiss: Task<Void, Never>?

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
    }

    func show(_ message: String, hint: String? = nil) {
        hide()
        let view = NSHostingView(rootView: HStack(spacing: 10) {
            if hint != nil { ProgressView().controlSize(.small) }
            else { Image.tidylineLogo }
            Text(message).font(.system(size: 14, weight: .medium))
                .frame(maxWidth: 350, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            if let hint { Text(hint).foregroundStyle(Color.muted).font(.callout) }
        }
        .fixedSize().padding(.horizontal, 18).padding(.vertical, 12)
        .foregroundStyle(Color.ink).background(Color.paper, in: RoundedRectangle(cornerRadius: 14)))
        panel.contentView = view
        let size = view.fittingSize
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        panel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 28,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        if hint == nil {
            dismiss = Task {
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { panel.orderOut(nil) }
            }
        }
    }

    func hide() {
        dismiss?.cancel()
        panel.orderOut(nil)
    }
}

// Each review or reading has its own state, independent of any open draft.
@MainActor
final class PassageWindow: NSWindowController, NSWindowDelegate {
    private static var windows: [PassageWindow] = []
    private var session: ReadingSession?
    private var source: NSRunningApplication?

    static func review(_ text: String) {
        let window = makeWindow(title: "Review in Tidyline", height: 464)
        window.contentView = NSHostingView(rootView: Editor(draft: Draft(message: text))
            .frame(minWidth: 460, minHeight: 430).ignoresSafeArea())
        present(window)
    }

    static func translate(_ text: String, action: MessageAction, source: NSRunningApplication?, origin: ReadingOrigin) {
        let window = makeWindow(title: "Translation", height: 420)
        let reader = TranslationReader(original: text, action: action, origin: origin) { [weak window] in
            window?.performClose(nil)
        }
        window.contentView = NSHostingView(rootView: reader
            .frame(minWidth: 380, minHeight: 270).ignoresSafeArea())
        present(window, source: source)
    }

    static func explain(_ text: String, focus: String = "", source: NSRunningApplication? = nil,
                        origin: ReadingOrigin = .init()) {
        let session = ReadingSession(passage: text, focus: focus)
        let window = makeWindow(title: "Explain in Tidyline", height: 630)
        window.contentView = NSHostingView(rootView: Reader(session: session)
            .frame(minWidth: 460, minHeight: 430).ignoresSafeArea())
        present(window, session: session, source: source)
        session.start(origin: origin)
    }

    private final class Window: NSWindow {
        override func sendEvent(_ event: NSEvent) {
            if event.type == .keyDown, event.keyCode == kVK_Escape,
               let session = (delegate as? PassageWindow)?.session {
                if session.pending != nil { session.cancel() } else { performClose(nil) }
                return
            }
            super.sendEvent(event)
        }
    }

    private static func makeWindow(title: String, height: CGFloat) -> NSWindow {
        let window = Window(contentRect: NSRect(x: 0, y: 0, width: 550, height: height),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        return window
    }

    private static func present(_ window: NSWindow, session: ReadingSession? = nil,
                                source: NSRunningApplication? = nil) {
        let controller = PassageWindow(window: window)
        controller.session = session
        controller.source = source
        windows.append(controller)
        window.delegate = controller
        window.center()
        NSApp.activate()
        controller.showWindow(nil)
    }

    func windowWillClose(_ notification: Notification) {
        session?.cancel()
        if window?.isKeyWindow == true { source?.activate() }
        Self.windows.removeAll { $0 === self }
    }
}
