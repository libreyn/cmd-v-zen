import Foundation
import ZenCompatibility

enum PasteAction: Equatable {
    case paste(String)
    case copy(Reason)

    enum Reason: Equatable {
        case permission, noWindow, changedWindow, heldKeys, changedClipboard, eventFailure

        var feedback: String {
            switch self {
            case .permission: return "Access unavailable. Use ⌘V to paste."
            case .noWindow: return "No verified window. Use ⌘V to paste."
            case .changedWindow: return "Window changed. Use ⌘V to paste."
            case .heldKeys: return "Shortcut still held. Use ⌘V to paste."
            case .changedClipboard: return "Clipboard changed. Select the clip again."
            case .eventFailure: return "Couldn’t send Paste. Use ⌘V to paste."
            }
        }
    }

    var title: String {
        switch self {
        case .paste(let name): return "Paste to " + name
        case .copy: return "Copy · Then ⌘V"
        }
    }

    static func permissionHint(on os: ZenOSVersion) -> String {
        if os.major == 27 && os.minor >= 3 {
            return "For direct paste, check the target app under System & App Protection Override. Or use ⌘V."
        }
        return "Enable direct paste or use ⌘V after selecting a clip."
    }

    static func resolve(name: String?, trusted: Bool, windowVerified: Bool) -> Self {
        guard trusted else { return .copy(.permission) }
        guard windowVerified, let name, !name.isEmpty else { return .copy(.noWindow) }
        return .paste(name)
    }
}

// Revalidate after the potentially blocking AX call and never retry a dispatched paste.
enum PasteDecision: Equatable {
    case send, wait, cancel(PasteAction.Reason)

    static func evaluate(attempts: Int, clipboardMatches: () -> Bool, active: () -> Bool,
                         modifiersHeld: () -> Bool, trusted: () -> Bool, focused: () -> Bool) -> Self {
        func check() -> Self? {
            guard clipboardMatches() else { return .cancel(.changedClipboard) }
            guard active() else { return .cancel(.changedWindow) }
            guard trusted() else { return .cancel(.permission) }
            guard !modifiersHeld() else { return attempts > 0 ? .wait : .cancel(.heldKeys) }
            return nil
        }
        if let result = check() { return result }
        let verified = focused()
        if let result = check() { return result }
        return verified ? .send : .cancel(.changedWindow)
    }
}
