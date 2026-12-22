import Foundation

@MainActor
func testProjects(source: URL) async throws {
    let directory = source.deletingLastPathComponent().appendingPathComponent("Project fixtures")
    let original = directory.appendingPathComponent(source.lastPathComponent)
    let project = directory.appendingPathComponent("Portrait.focale")
    let other = directory.appendingPathComponent("Other.focale")
    let manager = FileManager.default
    try manager.createDirectory(at: directory, withIntermediateDirectories: false)
    try manager.copyItem(at: source, to: original)
    let editor = Editor()
    @MainActor func settle() async throws {
        for _ in 0..<500 where editor.busy != nil { try await Task.sleep(for: .milliseconds(20)) }
        precondition(editor.busy == nil)
        await editor.analysis?.value
        await editor.pending?.value
    }

    editor.load([original])
    try await settle()
    let adjustments = Adjustments(
        aperture: 5.6, softness: 8, edge: -4, bokeh: .soft, center: CGPoint(x: 0.2, y: 0.4), radial: true,
        strokes: [MaskStroke(sharp: true, diameter: 0.05, points: [.zero, CGPoint(x: 0.08, y: 0.7)])],
        progression: 35, development: Development(camera: .leicaM6, film: .portra, printing: PrintLook.sage.settings),
        framing: Framing(ratio: .wide, turns: 1, straighten: 3, zoom: 140))
    let options = ExportOptions(jpeg: false, scale: .custom, longEdge: 250, ai: true, sharpness: 23)
    editor.adjustments = adjustments
    editor.options = options
    for edge in [0, 16_385] {
        let request = editor.exportValidationRequest
        editor.options.longEdge = edge
        editor.saveProject()
        precondition(editor.showingExport && !editor.exportAll && editor.exportValidationRequest == request + 1)
        precondition(editor.error == nil && editor.busy == nil && editor.hasUnexportedEdits)
        editor.endExport()
    }
    editor.options = options
    editor.saveProject(to: project)
    try await settle()
    precondition(editor.error == nil && editor.projectURL == project && !editor.hasUnexportedEdits)
    let stored = try PhotoProject.read(from: project)
    let resolved = try stored.original(beside: project, selected: nil)
    precondition(resolved == original && stored.adjustments == adjustments && stored.options == options)
    let data = try Data(contentsOf: project)
    var old = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    old["engineVersion"] = "1.1.2"
    try JSONSerialization.data(withJSONObject: old).write(to: other)
    let legacy = try PhotoProject.read(from: other)
    precondition(legacy.adjustments == adjustments)
    var filtered = adjustments
    filtered.development.filter = FilterSelection(id: "cacao", intensity: 47)
    let revised = PhotoProject(source: original, digest: stored.originalSHA256, adjustments: filtered, options: options)
    try revised.write(to: other)
    let restored = try PhotoProject.read(from: other)
    precondition(restored.adjustments == filtered)
    try manager.removeItem(at: other)
    precondition(data.count < 8192 && !String(decoding: data, as: UTF8.self).contains(directory.lastPathComponent))
    editor.load([project])
    try await settle()
    precondition(editor.file == original && editor.projectURL == project && editor.error == nil)
    precondition(editor.adjustments == adjustments && editor.options == options && !editor.canUndo)
    let recipe = PortableRecipe.collection[1]
    let url = directory.appendingPathComponent("Shared.focalerecipe")
    try recipe.encoded().write(to: url)
    editor.load([url])
    precondition(editor.recipePreview == recipe && editor.adjustments == adjustments && !editor.canUndo)
    editor.recipePreview = nil
    editor.adjustments = recipe.applying(to: editor.adjustments)
    precondition(editor.hasUnexportedEdits && editor.adjustments.strokes == adjustments.strokes)
    editor.undo()
    precondition(editor.adjustments == adjustments && !editor.hasUnexportedEdits && !editor.canUndo)
    editor.options.jpeg.toggle()
    precondition(editor.hasUnexportedEdits)
    editor.options = options
    editor.adjustments.aperture = 4
    precondition(editor.hasUnexportedEdits)
    editor.load([original]) { false }
    precondition(editor.projectURL == project && editor.busy == nil)
    editor.undo()
    precondition(!editor.hasUnexportedEdits)
    editor.redo()
    editor.save(to: directory.appendingPathComponent("Output.png"))
    try await settle()
    precondition(editor.hasUnexportedEdits && editor.saved != nil)
    let snapshot = editor.adjustments
    try manager.linkItem(at: original, to: other)
    editor.saveProject(to: other)
    try await settle()
    precondition(editor.error != nil && editor.hasUnexportedEdits && editor.projectURL == project)
    let originalBytes = try Data(contentsOf: source)
    precondition(originalBytes == (try? Data(contentsOf: original)))
    editor.error = nil
    try manager.removeItem(at: other)
    let moved = directory.appendingPathComponent("Moved.tiff")
    try manager.moveItem(at: original, to: moved)
    func checkUnavailableOriginal() async throws {
        editor.saveProject(to: project)
        try await settle()
        precondition(editor.error?.contains("Restore the exact original") == true)
        precondition(editor.projectURL == project && editor.file == original && editor.hasUnexportedEdits)
        precondition(editor.adjustments == snapshot && editor.options == options && editor.canUndo)
        precondition((try? Data(contentsOf: project)) == data)
        editor.error = nil
    }
    try await checkUnavailableOriginal()
    var changed = originalBytes
    changed[changed.startIndex] ^= 1
    try changed.write(to: original)
    try await checkUnavailableOriginal()
    precondition((try? Data(contentsOf: original)) == changed)
    try manager.removeItem(at: original)
    try manager.createSymbolicLink(at: original, withDestinationURL: moved)
    let alias = try stored.original(beside: project, selected: nil)
    precondition(alias == nil)
    editor.load([project], projectOriginal: project) { true }
    try await settle()
    precondition(editor.error != nil && editor.adjustments == snapshot && editor.hasUnexportedEdits)
    editor.error = nil
    editor.load([project], projectOriginal: moved) { true }
    try await settle()
    precondition(editor.file == moved && editor.adjustments == adjustments && !editor.hasUnexportedEdits)
    editor.load([project, moved])
    precondition(editor.error != nil && editor.file == moved)
    editor.error = nil

    func reject(_ mutate: (inout [String: Any]) -> Void) throws {
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        mutate(&object)
        try JSONSerialization.data(withJSONObject: object).write(to: other)
        precondition((try? PhotoProject.read(from: other)) == nil)
    }
    try reject { $0["schemaVersion"] = 2 }
    try reject { $0["engineVersion"] = "99.0.0" }
    try reject { $0["originalName"] = "../rotation.tiff" }
    try reject {
        var settings = $0["adjustments"] as! [String: Any]
        var crop = settings["framing"] as! [String: Any]
        crop["zoom"] = 0
        settings["framing"] = crop
        $0["adjustments"] = settings
    }
    try reject {
        var settings = $0["adjustments"] as! [String: Any]
        settings["strokes"] = [["sharp": true, "points": [[0.5, 1.1]], "diameter": 0.03]]
        $0["adjustments"] = settings
    }
    try reject {
        var settings = $0["options"] as! [String: Any]
        settings["longEdge"] = Int.max
        $0["options"] = settings
    }
    print("OK • projects, missing or changed photo, relink, edit protection, crop, brush and export validation")
}
