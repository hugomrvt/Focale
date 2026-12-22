import CoreTransferable
import Foundation
import ImageIO

// ./test.command [photos…]
@main
struct EngineTests {
    static func main() async throws {
        try await run()
    }

    @PhotoProcessing
    private static func run() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        let source = directory.appendingPathComponent("rotation.tiff")
        try Data("invalid".utf8).write(to: source)
        precondition((try? PortraitEngine(url: source)) == nil)
        makeFixture(at: source)

        let engine = try PortraitEngine(url: source)
        if CommandLine.arguments.dropFirst().first == "--without-upscaler" {
            try checkMissingUpscaler(engine, in: directory)
            return
        }
        try await testPhotosImport(source: source)
        try testDriveShortcuts(folder: directory, image: source)
        try await testProjects(source: source)
        try testFilters(engine, in: directory)
        try await testFilterMatch(in: directory)
        try testPortableRecipes(engine)
        precondition(engine.size == CGSize(width: 720, height: 1620))
        precondition(engine.original.width < 720 && engine.original.height == 1500)
        var settings = Adjustments(center: CGPoint(x: 0.3, y: 0.25), radius: 18, radial: true)
        let mask = try engine.render(settings, showMask: true)
        precondition(blueTint(mask, 0.3, 0.25) > 24)
        precondition(abs(blueTint(mask, 0.3, 0.75)) < 3)
        settings.foreground = 35
        let floor = try engine.render(settings, showMask: true)
        precondition(blueTint(floor, 0.3, 0.75) > 24)

        let png = try export(engine, settings, into: directory, jpeg: false)
        precondition(pixel(png, 0.01, 0.01)[3] == 0 && pixel(png, 0.5, 0.5)[3] == 255)
        precondition(contrast(png, 0.3) > 60 && contrast(png, 0.8) < 20)
        var noBlur = settings
        noBlur.portraitEnabled = false
        noBlur.exposure = -1
        let sharp = try export(engine, noBlur, into: directory, jpeg: false)
        precondition(contrast(sharp, 0.8) > 45 && pixel(sharp, 0.01, 0.01)[3] == 0)
        precondition(pixel(sharp, 0.3, 0.25) == pixel(png, 0.3, 0.25))
        noBlur.exposure = 0
        let plain = try export(engine, noBlur, into: directory, jpeg: false)
        precondition(pixel(sharp, 0.8, 0.25)[0] < pixel(plain, 0.8, 0.25)[0])
        let jpeg = try export(engine, settings, into: directory, jpeg: true)
        precondition(jpeg.width == png.width && jpeg.height == png.height)
        let bytes = try Data(contentsOf: source)
        let hard = directory.appendingPathComponent("hard.tiff")
        let symlink = directory.appendingPathComponent("sym.tiff")
        try FileManager.default.linkItem(at: source, to: hard)
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: source)
        for path in [source, hard, symlink] {
            precondition((try? engine.export(settings, to: path, jpeg: false)) == nil)
            precondition((try? Data(contentsOf: path)) == bytes)
        }
        print("OK • EXIF, transparency, mask, JPEG, PNG, and original file protection")
        settings.foreground = 0
        let line = [CGPoint(x: 0.3, y: 0.25), CGPoint(x: 0.88, y: 0.25)]
        settings.strokes = [
            MaskStroke(sharp: true, diameter: 0.12, points: line),
            MaskStroke(sharp: false, diameter: 0.12, points: [line[0]]),
        ]
        let painted = try engine.render(settings, showMask: true)
        precondition(blueTint(painted, 0.8, 0.25) > 24 && abs(blueTint(painted, 0.8, 0.75)) < 3)
        precondition(abs(blueTint(painted, 0.3, 0.25)) < 3)
        let corrected = try export(engine, settings, into: directory, jpeg: false)
        precondition(contrast(corrected, 0.8) > 60 && contrast(corrected, 0.3) < 20)
        try checkStyles(engine, settings)
        try await checkBatch(source: source, other: hard, engine: engine, settings: settings)
        try await checkDepth(engine, in: directory)
        try checkUpscaling()
        try await checkStudio(in: directory)
        try await checkPrints(in: directory)
        try await checkEditor(source: source)

        for file in CommandLine.arguments.dropFirst() {
            try autoreleasepool {
                let photo = try PortraitEngine(url: URL(fileURLWithPath: file))
                precondition(max(photo.original.width, photo.original.height) <= 1500)
                let before = try photo.render(Adjustments(), showMask: true)
                do {
                    _ = try photo.select(at: CGPoint(x: -1, y: 1))
                    preconditionFailure("Selection outside the image must fail")
                } catch {}
                let after = try photo.render(Adjustments(), showMask: true)
                precondition(before.dataProvider?.data == after.dataProvider?.data)
                if let id = try? photo.select(at: CGPoint(x: 0.87, y: 0.42)) {
                    let selected = try photo.render(Adjustments(subjectID: id), showMask: true)
                    precondition(selected.dataProvider?.data != before.dataProvider?.data)
                    let reset = try photo.render(Adjustments(), showMask: true)
                    precondition(before.dataProvider?.data == reset.dataProvider?.data)
                }
                let preview = try photo.render(Adjustments())
                precondition(preview.width == photo.original.width && preview.height == photo.original.height)
                _ = try export(photo, Adjustments(), into: directory, jpeg: true)
                print("OK •", photo.size, "Vision", photo.hasSubject)
            }
        }
    }

    @PhotoProcessing
    private static func checkStyles(_ engine: PortraitEngine, _ settings: Adjustments) throws {
        let style = SavedStyle("Reflections", from: Adjustments(aperture: 2, bokeh: .ring, warmth: 90))
        let decoded = try JSONDecoder().decode(SavedStyle.self, from: JSONEncoder().encode(style))
        var expected = settings
        expected.aperture = 2
        expected.bokeh = .ring
        expected.warmth = 90
        precondition(decoded == style && decoded.applying(to: settings) == expected)
        let warm = try engine.render(expected)
        precondition(blueTint(warm, 0.3, 0.25) < -5 && abs(blueTint(warm, 0.8, 0.25)) < 3)
        expected.bokeh = .soft
        let soft = try engine.render(expected)
        precondition(soft.dataProvider?.data != warm.dataProvider?.data)
        print("OK • brushes, styles, bokeh, and warmth")
    }

    private static func checkBatch(source: URL, other: URL, engine: PortraitEngine, settings: Adjustments) async throws
    {
        let folder = source.deletingLastPathComponent()
        let existing = folder.appendingPathComponent("rotation - Portrait.png")
        let sentinel = Data("existing".utf8)
        try sentinel.write(to: existing)
        let files = [source, existing, source, other]
        let batch = await BatchExport.run(
            files: files, directory: folder, settings: settings, options: ExportOptions(jpeg: false), reference: source,
            referenceEngine: engine
        ) { index, name, saved in
            precondition(files[index - 1].lastPathComponent == name)
            precondition(saved == [0, 1, 1, 2][index - 1])
        }
        precondition(batch.exported == 3 && batch.exportedReference && batch.failures.count == 1 && !batch.cancelled)
        precondition(batch.failedURLs == [existing] && batch.remaining == 0)
        precondition((try? Data(contentsOf: existing)) == sentinel)
        func output(_ name: String) -> CGImage {
            let file = folder.appendingPathComponent(name + ".png")
            return CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
        }
        precondition(contrast(output("rotation - Portrait 2"), 0.8) > 60)
        precondition(contrast(output("rotation - Portrait 3"), 0.8) > 60)
        precondition(contrast(output("hard - Portrait"), 0.8) < 20)
        var flashOnly = settings
        flashOnly.portraitEnabled = false
        flashOnly.development.flash = 60
        let flash = await BatchExport.run(
            files: [source], directory: folder, settings: flashOnly, options: ExportOptions(jpeg: false),
            reference: source, referenceEngine: engine
        ) { _, _, _ in }
        precondition(flash.exported == 1 && flash.fallbacks == 0 && flash.flashFallbacks == 1)
        let cancelled = await Task {
            await BatchExport.run(
                files: [source, other], directory: folder, settings: settings, options: ExportOptions(jpeg: true),
                reference: other
            ) {
                index, _, _ in
                if index == 2 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }.value
        precondition(cancelled.exported == 1 && cancelled.cancelled && cancelled.failures.isEmpty)
        precondition(cancelled.failedURLs.isEmpty && cancelled.remaining == 1)
        precondition(cancelled.report.hasPrefix("Stopped · 1 saved · 1 skipped"))
        precondition(!cancelled.exportedReference)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        precondition(!names.contains("hard - Portrait.jpg") && !names.contains { $0.hasPrefix(".focale-") })
        print("OK • batch export, duplicates, partial failure, reference image, and cancellation")
    }

    @MainActor
    private static func checkEditor(source: URL) async throws {
        let editor = Editor()
        func settle() async throws {
            for _ in 0..<500 where editor.busy != nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            await editor.analysis?.value
            await editor.pending?.value
            precondition(editor.error == nil && editor.busy == nil)
        }
        let provider = NSItemProvider(object: source as NSURL)
        let dropped = try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadTransferable(type: URL.self) { continuation.resume(with: $0) }
        }
        precondition(dropped.standardizedFileURL == source.standardizedFileURL)
        editor.load([dropped])
        precondition(editor.openingPhoto && editor.busy == "Opening photo…")
        try await settle()
        precondition(!editor.openingPhoto && !editor.hasUnexportedEdits)
        precondition(editor.mayLeave("Test") { preconditionFailure("Clean photo") })
        try await checkLivePreview(editor)
        guard let engine = editor.engine else { preconditionFailure("Photo failed to load") }
        precondition(editor.loadingImage == nil && editor.depthAvailable && !editor.depthLoading)
        editor.beginGesture()
        editor.adjustments.aperture = 4
        precondition(editor.hasUnexportedEdits && !editor.canUndo)
        var asked = false
        editor.load([source]) {
            asked = true
            return false
        }
        precondition(asked && editor.engine === engine && editor.busy == nil && editor.adjustments.aperture == 4)
        precondition(editor.undoTitle == "Undo Aperture")
        editor.undo()
        precondition(!editor.hasUnexportedEdits && editor.canRedo)
        precondition(editor.redoTitle == "Redo Aperture")
        let current = editor.adjustments
        try await checkViewerFocus(editor)
        editor.mode = .original
        editor.focus(CGPoint(x: 0.1, y: 0.1))
        precondition(editor.adjustments == current && !editor.canUndo)
        editor.mode = .split
        editor.comparison = .uniform
        try await settle()
        var plain = editor.adjustments
        plain.depthEnabled = false
        let comparison = try await engine.render(plain)
        precondition(editor.comparisonImage?.dataProvider?.data == comparison.dataProvider?.data)
        editor.mode = .mask
        editor.showBlur = true
        try await settle()
        let field = try await engine.render(editor.adjustments, showBlur: true)
        precondition(editor.image?.dataProvider?.data == field.dataProvider?.data && !editor.canUndo)
        editor.showBlur = false
        editor.mode = .portrait
        try await settle()
        editor.adjustments.radial = true
        editor.focus(CGPoint(x: 0.35, y: 0.66))
        let start = editor.adjustments
        editor.beginGesture()
        for i in 1...100 { editor.adjustments.highlights = Double(i) }
        await editor.pending?.value
        precondition(editor.image?.height == 1080)
        editor.endGesture()
        await editor.pending?.value
        precondition(editor.image?.height == 1500)
        editor.undo()
        precondition(editor.adjustments == start && editor.canRedo)
        editor.redo()
        precondition(editor.adjustments.highlights == 100)
        await editor.pending?.value
        let lastEdited = editor.image
        editor.mode = .mask
        editor.tool = .sharp
        precondition(editor.isPreparingMask && editor.image === lastEdited)
        editor.paint(at: .zero)
        precondition(editor.adjustments.strokes.isEmpty)
        try await settle()
        precondition(!editor.isPreparingMask)
        editor.adjustments.framing = Framing(ratio: .free, turns: 1, width: 10)
        try await settle()
        editor.undo()
        precondition(editor.isPreparingMask)
        editor.paint(at: .zero)
        precondition(editor.adjustments.strokes.isEmpty)
        try await settle()
        editor.paint(at: CGPoint(x: 0.22, y: 0.3))
        editor.paint(at: CGPoint(x: 0.75, y: 0.3))
        precondition(!editor.canUndo && !editor.canRedo)
        editor.endGesture()
        precondition(editor.undoTitle == "Undo Brush Stroke")
        editor.undo()
        precondition(editor.adjustments.strokes.isEmpty)
        editor.redo()
        precondition(editor.adjustments.strokes.first?.points.count == 2)
        editor.paint(at: CGPoint(x: 0.22, y: 0.3), inverted: true)
        editor.endGesture()
        precondition(editor.adjustments.strokes.last?.sharp == false)
        editor.undo()
        editor.mode = .split
        try await settle()
        let expected = try await engine.render(editor.adjustments)
        precondition(editor.image?.dataProvider?.data == expected.dataProvider?.data)
        let target = source.deletingLastPathComponent().appendingPathComponent("copy.png")
        editor.jpeg = false
        editor.beginGesture()
        editor.adjustments.development.exposure = 0.2
        await editor.pending?.value
        precondition(editor.image?.height == 1080)
        editor.save(to: target)
        editor.endGesture()
        try await settle()
        precondition(
            editor.image?.height == 1500 && editor.saved == target
                && FileManager.default.fileExists(atPath: target.path))
        precondition(!editor.hasUnexportedEdits && editor.canUndo)
        editor.zoom = 2
        editor.reset()
        try await settle()
        precondition(editor.engine === engine && editor.zoom == 2 && editor.mode == .portrait)
        precondition(editor.adjustments == Adjustments(radial: !editor.automatic))
        editor.undo()
        precondition(editor.adjustments.strokes.count == 1 && !editor.hasUnexportedEdits)
        editor.redo()
        await editor.pending?.value
        precondition(editor.adjustments.strokes.isEmpty)
        let invalid = source.deletingLastPathComponent().appendingPathComponent("absent.jpg")
        editor.load([invalid, source]) { preconditionFailure("Reset cleared edits") }
        try await settle()
        precondition(editor.referencePosition == "Reference 2 · 2 selected")
        precondition(editor.file == source && editor.batch.count == 2 && !editor.canUndo && !editor.canRedo)
        editor.adjustments.framing = Framing(ratio: .square, turns: 1)
        editor.adjustments.portraitEnabled = false
        editor.adjustments.development = Development(camera: .leicaM3, film: .triX, exposure: 0.6)
        editor.comparison = .noProfile
        editor.mode = .split
        editor.showClipping = true
        try await settle()
        var plainFilm = editor.adjustments
        plainFilm.development = plainFilm.development.withoutProfile
        let neutral = try await editor.engine?.render(plainFilm)
        precondition(editor.comparisonImage?.dataProvider?.data == neutral?.dataProvider?.data)
        precondition(editor.referenceImage?.width == editor.image?.height && editor.clippingImage != nil)
        let beforePrint = editor.adjustments
        let beforeImage = editor.image
        editor.adjustments.development.filter = FilterPreset.all[0].selection
        editor.comparison = .noFilter
        try await settle()
        precondition(editor.comparisonImage?.dataProvider?.data == beforeImage?.dataProvider?.data)
        editor.undo()
        try await settle()
        precondition(editor.adjustments == beforePrint && editor.comparison == .original)
        editor.adjustments.development.printSettings = PrintLook.holiday.settings
        editor.comparison = .noPrint
        try await settle()
        precondition(editor.comparisonImage?.dataProvider?.data == beforeImage?.dataProvider?.data)
        precondition(editor.image?.dataProvider?.data != beforeImage?.dataProvider?.data)
        editor.undo()
        try await settle()
        precondition(editor.adjustments == beforePrint && editor.canRedo)
        editor.redo()
        editor.comparison = .noProfile
        try await settle()
        precondition(editor.comparisonImage?.dataProvider?.data == neutral?.dataProvider?.data)
        precondition(editor.adjustments.development.printing == PrintLook.holiday.settings)
        editor.options = ExportOptions(jpeg: false, scale: .quadruple, ai: true)
        let interrupted = target.deletingLastPathComponent().appendingPathComponent("interrupted.png")
        editor.save(to: interrupted)
        precondition(editor.canStop)
        editor.stopExport()
        precondition(editor.isStopping && editor.busy == "Stopping…")
        precondition(!editor.mayLeave("Test") { preconditionFailure("Stop still pending") })
        try await settle()
        precondition(editor.exportStopped)
        precondition(
            !editor.canStop && editor.saved == nil && !FileManager.default.fileExists(atPath: interrupted.path))
        precondition(editor.hasUnexportedEdits)
        editor.options = ExportOptions(scale: .custom, longEdge: 0)
        editor.exportBatch()
        precondition(editor.error == nil && editor.busy == nil && editor.exportValidationRequest > 0)
        testExportFeedback(editor)
        let other = source.deletingLastPathComponent().appendingPathComponent("second.tiff")
        try FileManager.default.copyItem(at: source, to: other)
        let hard = other.appendingPathExtension("hard")
        let symlink = other.appendingPathExtension("sym")
        try FileManager.default.linkItem(at: other, to: hard)
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: other)
        let original = try Data(contentsOf: other)
        editor.load([source, other]) { true }
        try await settle()
        editor.options = ExportOptions(jpeg: false)
        editor.adjustments.development.exposure = 0.3
        for destination in [other, hard, symlink] {
            editor.save(to: destination)
            for _ in 0..<500 where editor.busy != nil { try await Task.sleep(for: .milliseconds(20)) }
            precondition(editor.busy == nil && editor.error != nil && editor.saved == nil)
            precondition(editor.canRetryExport)
            precondition(editor.hasUnexportedEdits)
            precondition((try? Data(contentsOf: destination)) == original)
            editor.error = nil
        }
        // “Export Without Depth” produces a different snapshot while analysis is pending.
        var fallback = editor.adjustments
        fallback.depthEnabled = false
        fallback.flashUsesDepth = false
        editor.save(to: target, using: fallback)
        try await settle()
        precondition(editor.saved == target && editor.hasUnexportedEdits && editor.savedWithoutDepth)
        editor.beginExport()
        editor.save(to: target)
        try await settle()
        precondition(editor.saved == target && !editor.hasUnexportedEdits)
        editor.saved = nil
        precondition(!editor.showingExport && editor.lastExport == target)
        print("OK • single export protects other originals in the batch and their links")
        editor.adjustments.development.exposure = 0.4
        editor.load([invalid]) { true }
        for _ in 0..<500 where editor.busy != nil { try await Task.sleep(for: .milliseconds(20)) }
        precondition(editor.file == source && editor.error != nil && editor.loadingImage == nil)
        precondition(editor.error?.contains(invalid.lastPathComponent) == true && !editor.openingPhoto)
        precondition(editor.hasUnexportedEdits && editor.adjustments.development.exposure == 0.4)
        editor.error = nil
        editor.undo()
        precondition(!editor.hasUnexportedEdits)
        editor.redo()
        // A tight reference crop would exceed 4×. The selected file only needs downsampling.
        editor.adjustments.framing = Framing(ratio: .free, width: 10, height: 10)
        editor.options = ExportOptions(scale: .custom, longEdge: 700, ai: true)
        precondition((try? editor.options.target(for: editor.displayedSize)) == nil)
        editor.startBatch([other], to: source.deletingLastPathComponent())
        try await settle()
        precondition(editor.hasUnexportedEdits && editor.batchReport == "1 saved")
        editor.options = ExportOptions(jpeg: false)
        editor.undo()
        editor.startBatch([invalid, source], to: source.deletingLastPathComponent())
        try await settle()
        precondition(!editor.hasUnexportedEdits)
        precondition(editor.lastExport == source.deletingLastPathComponent() && editor.failedURLs == [invalid])
        editor.retryFailed()
        precondition(editor.showingExport && editor.exportAll && editor.outputFiles == [invalid])
        precondition(!editor.outputIncludesReference && editor.busy == nil)
        precondition(editor.referencePosition == "Reference not included")
        editor.exportAll = false
        precondition(editor.referencePosition.isEmpty)
        editor.options = ExportOptions(scale: .custom, longEdge: 0)
        editor.exportBatch()
        precondition(editor.exportAll && editor.busy == nil && editor.showingExport)
        editor.endExport()
        precondition(!editor.exportAll && editor.outputFiles == [source, other])
        print("OK • excluded reference does not block valid sizes. Retry targets failed files only")
        print("OK • discard confirmation, canceled and failed operations, undo and partial batch export")
        print("OK • open, 100 adjustments, comparison with and without a profile, export, undo, and reset")
    }

    private static func makeFixture(at url: URL) {
        let canvas = CGContext(
            data: nil, width: 1620, height: 720, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for x in stride(from: 40, to: 1580, by: 8) {
            canvas.setFillColor(gray: x.isMultiple(of: 16) ? 0.25 : 0.65, alpha: 1)
            canvas.fill(CGRect(x: x, y: 40, width: 8, height: 640))
        }
        let target = CGImageDestinationCreateWithURL(url as CFURL, "public.tiff" as CFString, 1, nil)!
        CGImageDestinationAddImage(target, canvas.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary)
        precondition(CGImageDestinationFinalize(target))
    }

    static func pixel(_ image: CGImage, _ x: CGFloat, _ y: CGFloat) -> [UInt8] {
        let rect = CGRect(x: floor(CGFloat(image.width) * x), y: floor(CGFloat(image.height) * y), width: 1, height: 1)
        let canvas = CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        canvas.draw(image.cropping(to: rect)!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Array(UnsafeBufferPointer(start: canvas.data!.assumingMemoryBound(to: UInt8.self), count: 4))
    }

    private static func blueTint(_ image: CGImage, _ x: CGFloat, _ y: CGFloat) -> Int {
        let color = pixel(image, x, y)
        return Int(color[2]) - Int(color[0])
    }

    // The rotated fixture contains alternating horizontal stripes eight pixels high.
    private static func contrast(_ image: CGImage, _ x: CGFloat) -> Int {
        abs(Int(pixel(image, x, 0.25)[0]) - Int(pixel(image, x, 0.25 + 8.0 / 1620)[0]))
    }

    @PhotoProcessing
    private static func export(_ engine: PortraitEngine, _ settings: Adjustments, into directory: URL, jpeg: Bool)
        throws -> CGImage
    {
        let output = directory.appendingPathComponent(jpeg ? "output.jpg" : "output.png")
        try engine.export(settings, to: output, jpeg: jpeg)
        let result = CGImageSourceCreateWithURL(output as CFURL, nil)!
        let full = CGImageSourceCreateImageAtIndex(result, 0, nil)!
        precondition(engine.size == CGSize(width: full.width, height: full.height))
        precondition(CGImageSourceGetType(result) as String? == (jpeg ? "public.jpeg" : "public.png"))
        return full
    }
}
