import SwiftUI

@MainActor
final class FocaleDelegate: NSObject, NSApplicationDelegate {
    weak var editor: Editor?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let editor else { return .terminateNow }
        return editor.mayLeave("Quit Focale?", afterExport: { sender.terminate(nil) })
            ? .terminateNow : .terminateCancel
    }
}

// SwiftUI owns the window delegate. Forward its existing behavior, including close vetoes.
struct WindowGuard: NSViewRepresentable {
    @ObservedObject var editor: Editor
    let lifecycle: FocaleDelegate

    func makeNSView(context: Context) -> Bridge {
        let view = Bridge()
        view.lifecycle = lifecycle
        lifecycle.editor = editor
        return view
    }

    func updateNSView(_ view: Bridge, context: Context) {
        view.window?.isDocumentEdited = editor.hasUnexportedEdits
    }

    final class Bridge: NSView, NSWindowDelegate {
        weak var lifecycle: FocaleDelegate?
        nonisolated(unsafe) private weak var original: NSWindowDelegate?

        override func viewWillMove(toWindow target: NSWindow?) {
            if let window, window.delegate === self { window.delegate = original }
            super.viewWillMove(toWindow: target)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.delegate !== self else { return }
            original = window.delegate
            window.delegate = self
        }

        nonisolated override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || original?.responds(to: selector) == true
        }

        nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
            original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector)
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            guard original?.windowShouldClose?(sender) != false else { return false }
            return lifecycle?.editor?.mayLeave("Close this photo?") { [weak sender] in
                sender?.performClose(nil)
            } ?? true
        }

        func windowWillClose(_ notification: Notification) {
            lifecycle?.editor = nil
            original?.windowWillClose?(notification)
        }
    }
}
