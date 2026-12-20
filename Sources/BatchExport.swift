import Darwin
import Foundation

struct BatchResult: Sendable {
    var exported = 0
    var fallbacks = 0
    var failures: [String] = []
    var cancelled = false
}

enum BatchExport {
    @PhotoProcessing
    static func run(
        files: [URL], directory: URL, settings: Adjustments, options: ExportOptions, reference: URL? = nil,
        referenceEngine: PortraitEngine? = nil,
        progress: @escaping @MainActor @Sendable (Int, String) -> Void
    ) async -> BatchResult {
        var result = BatchResult()
        for (index, file) in files.enumerated() {
            do {
                try Task.checkCancellation()
                await progress(index + 1, file.lastPathComponent)
                try Task.checkCancellation()
                let isReference = file.standardizedFileURL == reference?.standardizedFileURL
                let engine: PortraitEngine
                if isReference, let referenceEngine {
                    // Subject IDs belong to the original Vision observation.
                    engine = referenceEngine
                } else {
                    engine = try autoreleasepool { try PortraitEngine(url: file) }
                    if settings.usesDepth || (settings.flashUsesDepth && settings.development.needsFlash) {
                        let analysis = await DepthAnalyzer.shared.analyze(url: file, image: engine.original)
                        try Task.checkCancellation()
                        engine.depthMap = analysis.map
                    }
                }
                var a = settings
                if !isReference {
                    a.strokes = []
                    a.framing = Framing()
                    a.subjectID = nil
                    a.focusPoint = nil
                    a.radial = !engine.hasSubject
                    a.center = CGPoint(x: 0.5, y: 0.5)
                }
                try Task.checkCancellation()
                try autoreleasepool {
                    guard directory.isFileURL else { throw CocoaError(.fileWriteInvalidFileName) }
                    let folder = directory.appendingPathComponent(".focale-" + UUID().uuidString)
                    try FileManager.default.createDirectory(
                        at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                    defer { try? FileManager.default.removeItem(at: folder) }
                    let draft = folder.appendingPathComponent("portrait")
                    try engine.export(a, to: draft, options: options)
                    let stem = file.deletingPathExtension().lastPathComponent + " - Portrait"
                    let ext = options.jpeg ? ".jpg" : ".png"
                    var number = 1
                    while true {
                        try Task.checkCancellation()
                        let suffix = number == 1 ? "" : " \(number)"
                        let target = directory.appendingPathComponent(stem + suffix + ext)
                        // RENAME_EXCL also protects files created while rendering.
                        if renamex_np(draft.path, target.path, UInt32(RENAME_EXCL)) == 0 { break }
                        guard errno == EEXIST else { throw CocoaError(.fileWriteUnknown) }
                        number += 1
                    }
                }
                if a.usesDepth && engine.depthMap == nil { result.fallbacks += 1 }
                result.exported += 1
            } catch is CancellationError {
                result.cancelled = true
                break
            } catch {
                let message =
                    (error as? LocalizedError)?.errorDescription ?? "Couldn’t write to the selected folder."
                result.failures.append("\(file.lastPathComponent) — \(message)")
            }
        }
        return result
    }
}
