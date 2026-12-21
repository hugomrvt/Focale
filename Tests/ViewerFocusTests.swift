import Foundation

@MainActor
func checkViewerFocus(_ editor: Editor) async throws {
    guard let engine = editor.engine else { preconditionFailure("Missing focus fixture") }
    let original = editor.adjustments
    var before = original
    before.radial = false
    before.focusPoint = CGPoint(x: 0.2, y: 0.8)
    before.framing = Framing(ratio: .free, turns: 1, width: 80, x: 100)
    editor.adjustments = before
    editor.zoom = 2
    await editor.pending?.value

    // Click through the rotated crop into the transparent border of the striped fixture.
    let layout = before.framing.layout(for: engine.size)
    let point = layout.sourcePoint(CGPoint(x: 0.99, y: 0.01))
    var selected: Bool?
    editor.focus(point) { selected = $0 }
    for _ in 0..<500 where editor.busy != nil {
        try await Task.sleep(for: .milliseconds(20))
    }
    precondition(selected == false && editor.focusHint == point && editor.adjustments == before)
    editor.zoom = 1
    editor.useRadialFocusHere()
    precondition(editor.focusHint == nil && editor.adjustments.radial && editor.adjustments.center == point)
    editor.undo()
    precondition(editor.adjustments == before)
    editor.undo()
    precondition(editor.adjustments == original && !editor.canUndo)
    await editor.pending?.value
}
