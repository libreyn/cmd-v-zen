import SwiftUI

// Feedback after dismissal must never take key focus or show clipboard data.
@MainActor
final class Feedback {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private var hide: DispatchWorkItem?

    func show(_ reason: PasteAction.Reason, near frame: NSRect) {
        dismiss()
        let view = NSHostingView(rootView: Text(reason.feedback)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule()))
        let size = view.fittingSize
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = view
        panel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.minY + 8,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        let task = DispatchWorkItem { [weak panel] in panel?.orderOut(nil) }
        hide = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: task)
    }

    func dismiss() {
        hide?.cancel()
        hide = nil
        panel.orderOut(nil)
    }
}
