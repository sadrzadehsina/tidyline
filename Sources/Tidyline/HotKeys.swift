import Carbon.HIToolbox

enum QuickAction: UInt32, CaseIterable {
    case polish = 1, review, translate, cancel, explain, save, search

    var title: String {
        switch self {
        case .polish: "Polish in place"
        case .review: "Open for review"
        case .translate: "Translate to English"
        case .cancel: "Cancel"
        case .explain: "Explain selection"
        case .save: "Save selection to Library"
        case .search: "Personal Knowledge Search"
        }
    }

    var readsDocument: Bool { self == .translate || self == .explain || self == .save }

    enum Destination: Equatable {
        case polishInPlace, review, translation(MessageAction), explanation, cancel, save, search
    }

    func destination(for text: String) -> Destination {
        switch self {
        case .polish: return .polishInPlace
        case .translate:
            let detected = MessageAction.detect(text)
            return .translation(detected == .polish ? .english : detected)
        case .review: return .review
        case .explain: return .explanation
        case .save: return .save
        case .search: return .search
        case .cancel: return .cancel
        }
    }
}

enum ShortcutSet: String, CaseIterable {
    case off = "Off"
    case option = "Option"
    case controlOption = "Control + Option"
    case commandOption = "Command + Option"

    func binding(for action: QuickAction) -> (key: Int, modifiers: Int, label: String)? {
        if action == .cancel { return (kVK_Escape, 0, "Esc") }
        let flags: Int
        let prefix: String
        switch self {
        case .off: return nil
        case .option: (flags, prefix) = (optionKey, "⌥")
        case .controlOption: (flags, prefix) = (controlKey | optionKey, "⌃⌥")
        case .commandOption: (flags, prefix) = (cmdKey | optionKey, "⌥⌘")
        }
        if action == .explain { return (kVK_ANSI_E, flags, prefix + "E") }
        if action == .translate { return (kVK_ANSI_T, flags, prefix + "T") }
        if action == .save { return (kVK_ANSI_S, flags, prefix + "S") }
        if action == .search { return (kVK_ANSI_F, flags, prefix + "F") }
        if action == .review { return (kVK_Space, flags | shiftKey, "⇧" + prefix + "Space") }
        return (kVK_Space, flags, prefix + "Space")
    }
}

// Carbon delivers only registered shortcuts, without observing other keystrokes.
@MainActor
final class HotKeys {
    private var keys: [QuickAction: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    nonisolated private static let signature: UInt32 = 0x54494459 // TIDY

    func configure(_ set: ShortcutSet) -> String? {
        for action in QuickAction.allCases { unregister(action) }
        guard set != .off else { return nil }
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                          EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                      id.signature == HotKeys.signature, let action = QuickAction(rawValue: id.id)
                else { return OSStatus(eventNotHandledErr) }
                MainActor.assumeIsolated { QuickActions.shared.perform(action) }
                return noErr
            }, 1, &type, nil, &handler)
            guard status == noErr else { return "Couldn’t start keyboard shortcuts. Restart Tidyline." }
        }
        for action in QuickAction.allCases where action != .cancel {
            if !register(action, in: set) {
                for key in QuickAction.allCases { unregister(key) }
                return "\(set.binding(for: action)!.label) is unavailable. Choose another shortcut set."
            }
        }
        return nil
    }

    func register(_ action: QuickAction, in set: ShortcutSet) -> Bool {
        guard let binding = set.binding(for: action) else { return false }
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: action.rawValue)
        let status = RegisterEventHotKey(UInt32(binding.key), UInt32(binding.modifiers), id,
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
        keys[action] = ref
        return status == noErr
    }

    func unregister(_ action: QuickAction) {
        if let ref = keys.removeValue(forKey: action) { UnregisterEventHotKey(ref) }
    }
}
