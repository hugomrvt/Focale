import AppKit
import Combine
import Sparkle

@MainActor
final class FocaleUpdates: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate, SUVersionDisplay {
    @Published private(set) var canCheck = false
    weak var editor: Editor?
    @Published private var restart: (() -> Void)?
    var restartPending: Bool { restart != nil }
    private var pendingInstall: AnyCancellable?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)

    nonisolated func standardUserDriverRequestsVersionDisplayer() -> (any SUVersionDisplay)? { self }

    // Keep build numbers for update ordering only, even when two releases have the same display name.
    nonisolated func formatUpdateVersion(
        fromUpdate update: SUAppcastItem,
        andBundleDisplayVersion current: AutoreleasingUnsafeMutablePointer<NSString>,
        withBundleVersion build: String
    ) -> String {
        update.displayVersionString
    }

    override init() {
        super.init()
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    func check(editor: Editor) {
        guard editor.busy == nil, !editor.waitingForExport else { return }
        if restartPending {
            resumeIfReady()
            return
        }
        guard canCheck else { return }
        if editor.hasUnexportedEdits {
            let alert = NSAlert()
            alert.messageText = "Check for updates?"
            alert.informativeText = "Installing an update restarts Focale. Save your project or export a copy first."
            alert.addButton(withTitle: "Check for Updates")
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        self.editor = editor
        controller.checkForUpdates(nil)
    }

    // An export can start while Sparkle is downloading the update.
    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock install: @escaping () -> Void
    ) -> Bool {
        postponeIfNeeded(install)
    }

    func postponeIfNeeded(_ install: @escaping () -> Void) -> Bool {
        guard let editor,
            editor.busy != nil || editor.hasUnexportedEdits || editor.waitingForExport
                || editor.error != nil || editor.exportStopped || editor.batchReport != nil
                || NSApp.modalWindow != nil || NSApp.mainWindow?.attachedSheet != nil
        else { return false }
        restart = install
        pendingInstall = editor.$busy.first { $0 == nil }.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.resumeIfReady() }
        return true
    }

    private func resumeIfReady() {
        guard let editor, let restart, editor.busy == nil, !editor.waitingForExport,
            editor.error == nil, editor.batchReport == nil, !editor.exportStopped,
            NSApp.modalWindow == nil, NSApp.mainWindow?.attachedSheet == nil
        else { return }
        if editor.hasUnexportedEdits {
            let alert = NSAlert()
            alert.messageText = "Focale is ready to update"
            let project = editor.projectURL != nil
            alert.informativeText =
                "Save your edits, then choose Focale → Restart to Finish Updating."
            alert.addButton(withTitle: "Restart Later").keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: project ? "Save Project…" : "Export a Copy…")
            if alert.runModal() == .alertSecondButtonReturn {
                if project { editor.saveProject() } else { editor.export() }
            }
            return
        }
        self.restart = nil
        pendingInstall = nil
        restart()
    }
}
