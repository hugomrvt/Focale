import CoreGraphics
import Foundation

extension EngineTests {
    @MainActor
    static func checkLivePreview(_ editor: Editor) async throws {
        guard let engine = editor.engine, let initial = editor.image else {
            preconditionFailure("Photo failed to load")
        }
        let start = editor.adjustments
        editor.beginGesture()
        editor.adjustments.development.exposure = 0.1
        let first = editor.pending
        editor.adjustments.development.exposure = 0.2
        precondition(first?.isCancelled == false)

        // Send events faster than the renderer can process them until the first preview appears.
        let deadline = ContinuousClock.now + .seconds(5)
        var tick = 0
        while editor.image === initial && ContinuousClock.now < deadline {
            tick += 1
            editor.adjustments.development.exposure = Double(1 + tick % 20) / 10
            try await Task.sleep(for: .milliseconds(1))
        }
        precondition(editor.image !== initial && editor.image?.height == 1080 && editor.error == nil)

        editor.adjustments.development.exposure = -0.5
        await editor.pending?.value
        let latest = try await engine.render(editor.adjustments, interactive: true)
        precondition(editor.image?.dataProvider?.data == latest.dataProvider?.data)
        editor.adjustments = start
        editor.endGesture()
        await editor.pending?.value
        precondition(editor.image?.dataProvider?.data == initial.dataProvider?.data && !editor.canUndo)
        print("OK • continuous previews, latest adjustment, and full preview without extra undo steps")
    }
}
