import Foundation

@MainActor
func testPhotosImport(source: URL) async throws {
    let manager = FileManager.default
    let folder = source.deletingLastPathComponent().appendingPathComponent("Imports", isDirectory: true)
    try manager.createDirectory(at: folder, withIntermediateDirectories: false)
    let bytes = try Data(contentsOf: source)
    let editor = Editor()
    func settle() async throws {
        for _ in 0..<500 where editor.busy != nil { try await Task.sleep(for: .milliseconds(20)) }
        precondition(editor.busy == nil && !editor.canStop && !editor.openingPhoto)
        await editor.analysis?.value
        await editor.pending?.value
    }

    editor.importPhotos(PhotosImport(count: 1) { _ in bytes }, into: folder)
    precondition(editor.openingPhoto && editor.canStop)
    try await settle()
    guard let first = editor.file else { preconditionFailure(editor.error ?? "Missing imported photo") }
    precondition(
        editor.error == nil && editor.batch.isEmpty
            && first.deletingLastPathComponent().lastPathComponent == "Focale Photos")
    precondition((try? Data(contentsOf: first)) == bytes)
    editor.adjustments.aperture = 4
    let edits = editor.adjustments
    let pair = PhotosImport(count: 2) { _ in bytes }
    editor.importPhotos(pair, into: folder) { false }
    precondition(editor.busy == nil && editor.hasUnexportedEdits)

    let unavailable = PhotosImport(count: 2) { index in index == 0 ? bytes : Data("invalid".utf8) }
    editor.importPhotos(unavailable, into: folder) { true }
    try await settle()
    precondition(editor.error?.contains("Photo 2") == true && editor.file == first && editor.adjustments == edits)
    editor.error = nil

    let interrupted = PhotosImport(count: 2) { index in
        if index == 1 {
            await MainActor.run {
                precondition(editor.busy?.contains("2 of 2") == true)
                editor.stopExport()
                precondition(editor.isStopping)
            }
        }
        return bytes
    }
    editor.importPhotos(interrupted, into: folder) { true }
    try await settle()
    precondition(
        editor.error == nil && editor.file == first && editor.adjustments == edits && editor.hasUnexportedEdits)
    let contents = try manager.contentsOfDirectory(atPath: folder.path)
    precondition(contents == ["Focale Photos"])

    editor.importPhotos(pair, into: folder) { true }
    try await settle()
    guard let reference = editor.file else { preconditionFailure(editor.error ?? "Missing imported batch") }
    precondition(editor.error == nil && editor.batch.count == 2 && editor.batch.first == reference)
    precondition(reference.deletingLastPathComponent().lastPathComponent == "Focale Photos 2")
    precondition(Set([first] + editor.batch).count == 3)
    for url in [first] + editor.batch { precondition((try? Data(contentsOf: url)) == bytes) }
    let project = reference.deletingLastPathComponent().appendingPathComponent("Imported.focale")
    editor.saveProject(to: project)
    try await settle()
    let restored = try PhotoProject.read(from: project).original(beside: project, selected: nil)
    precondition(restored == reference)
    let lateEdit = PhotosImport(count: 1) { _ in
        await MainActor.run { editor.adjustments.aperture = 4 }
        return bytes
    }
    editor.importPhotos(lateEdit, into: folder)
    try await settle()
    precondition(editor.file == reference && editor.hasUnexportedEdits && editor.adjustments.aperture == 4)
    precondition(editor.error?.contains("Focale Photos 3") == true)
    print("OK • Photos import, preserved bytes, batch, collisions, cancellation, protected edits and project reference")
}
