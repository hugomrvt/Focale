import Foundation

@MainActor
func testExportFeedback(_ editor: Editor) {
    let originalOptions = editor.options
    let originalMode = editor.mode
    let originalVisibility = editor.inspectorVisible
    defer {
        editor.options = originalOptions
        editor.mode = originalMode
        editor.inspectorVisible = originalVisibility
    }

    // Both commands must reveal the same inline correction before any panel opens.
    let request = editor.exportValidationRequest
    editor.mode = .original
    editor.inspectorVisible = false
    editor.options = ExportOptions(scale: .custom, longEdge: 0)
    editor.export()
    precondition(editor.exportValidationRequest == request + 1 && editor.inspectorVisible)
    precondition(editor.mode == .portrait && editor.error == nil && editor.busy == nil)
    editor.mode = .mask
    editor.inspectorVisible = false
    editor.options = ExportOptions(scale: .custom, longEdge: 16_384, ai: true)
    editor.exportBatch()
    precondition(editor.exportValidationRequest == request + 2 && editor.inspectorVisible)
    precondition(editor.mode == .portrait && !editor.waitingForExport && editor.busy == nil)

    let failures = ["A.jpg — file missing", "B.png — permission denied"]
    precondition(BatchResult(exported: 8).report == "8 saved")
    let mixed = BatchResult(exported: 6, fallbacks: 3, flashFallbacks: 2, failures: failures)
    precondition(mixed.report.hasPrefix("6 saved · 2 failed\n"))
    precondition(mixed.report.contains("Uniform blur without depth · 3"))
    precondition(mixed.report.contains("Mask-based flash without depth · 2"))
    precondition(BatchResult(failures: failures).report.hasPrefix("No files saved · 2 failed\n"))
    precondition(BatchResult(exported: 3, cancelled: true).report == "Stopped · 3 saved")
    let stopped = BatchResult(exported: 1, failures: failures, cancelled: true)
    precondition(stopped.report.hasPrefix("Stopped · 1 saved · 2 failed\n"))
    precondition(stopped.report.contains(failures[1]))
    print("OK • inline export validation and batch reports for completed, mixed, failed and stopped runs")
}
