import SwiftUI
import UniformTypeIdentifiers

enum Preview: String, CaseIterable {
    case original = "Original"
    case portrait = "Edited"
    case split = "Compare"
    case mask = "Mask"
}

enum Comparison: String, CaseIterable {
    case original = "Original"
    case uniform = "Uniform Blur"
    case noProfile = "No Profile or Print"
    case noPrint = "No Print"
}

enum MaskTool: String, CaseIterable {
    case select = "Select"
    case sharp = "Sharp"
    case blur = "Blur"
}

struct SecretCode {
    static let preference = "Focale.afterglowUnlocked"
    private static let keys: [KeyEquivalent] = [
        .upArrow, .upArrow, .downArrow, .downArrow, .leftArrow, .rightArrow, .leftArrow, .rightArrow, "b", "a",
    ]
    private var step = 0
    private var lastKey: TimeInterval = 0

    mutating func accept(_ key: KeyEquivalent, at time: TimeInterval) -> Bool {
        if time - lastKey > 1.8 { step = 0 }
        lastKey = time
        if key == Self.keys[step] {
            step += 1
        } else {
            step = key == .upArrow ? (step == 2 ? 2 : 1) : 0
        }
        guard step == Self.keys.count else { return false }
        step = 0
        return true
    }
}

@MainActor
final class Editor: ObservableObject {
    @Published private(set) var engine: PortraitEngine?
    @Published private(set) var image: CGImage?
    @Published private(set) var loadingImage: CGImage?
    @Published private(set) var openingID: UUID?
    @Published private(set) var isPreparingMask = false
    @Published private(set) var file: URL?
    @Published private(set) var batch: [URL] = []
    @Published private(set) var batchIndex = 0
    @Published private(set) var batchFolder: URL?
    @Published var batchReport: String?
    @Published private var batchTask: Task<Void, Never>?
    @Published private var saveTask: Task<Void, Never>?
    @Published private(set) var exportValidationRequest = 0
    @Published private(set) var savedWithoutDepth = false
    @Published var exportStopped = false
    var canStop: Bool { saveTask != nil || batchTask != nil }
    var isStopping: Bool { saveTask?.isCancelled == true || batchTask?.isCancelled == true }
    @Published private var incoming: [URL] = []
    var openingPhoto: Bool { openingID != nil || !incoming.isEmpty }
    private var openTask: Task<Void, Never>?
    @Published private(set) var busy: String?
    @Published var inspectorVisible = true
    @Published var peeking = false
    @Published var comparison = Comparison.original {
        didSet {
            comparisonImage = nil
            if mode == .split { update() }
        }
    }
    @Published private(set) var referenceImage: CGImage?
    @Published private(set) var clippingImage: CGImage?
    @Published var showClipping = false { didSet { update() } }
    @Published var inspecting = false
    @Published var options = ExportOptions()
    var jpeg: Bool {
        get { options.jpeg }
        set { options.jpeg = newValue }
    }
    var displayedSize: CGSize {
        engine.map { adjustments.framing.size(for: $0.size) } ?? .zero
    }
    func thumbnail(for recipe: PhotoRecipe) async -> CGImage? {
        try? await engine?.thumbnail(for: recipe)
    }
    func showLoupe() {
        guard busy == nil, engine != nil else { return }
        guard !depthLoading || !(adjustments.usesDepth || adjustments.development.needsFlash) else { return }
        inspecting = true
    }
    @Published var showBlur = false { didSet { if mode == .mask { update() } } }
    @Published private(set) var comparisonImage: CGImage?
    @Published private(set) var depthLoading = false
    @Published private(set) var depthAvailable = false
    // Keep a missed click in the original image's coordinates, even across crop and zoom changes.
    @Published private(set) var focusHint: CGPoint?
    private(set) var analysis: Task<Void, Never>?
    private var stagedDepth: DepthAnalyzer.Result?
    private var embedded = false
    private enum ExportRequest { case copy, batch }
    @Published private var waitingExport: (id: UUID, request: ExportRequest)?
    var waitingForExport: Bool { waitingExport != nil }

    var depthStatus: String {
        guard adjustments.needsExportDepth else {
            return adjustments.portraitEnabled ? "Uniform blur" : "Blur off"
        }
        if depthLoading { return "Analyzing depth…" }
        if !depthAvailable { return adjustments.usesDepth ? "Uniform blur" : "Flash uses the focus mask" }
        return embedded ? "Embedded depth" : "Depth estimated"
    }

    @Published var adjustments = Adjustments() {
        didSet {
            guard adjustments != oldValue else { return }
            if mode == .mask && adjustments.framing != oldValue.framing { isPreparingMask = true }
            if !restoring && gestureStart == nil { remember(oldValue) }
            if !adjustments.portraitEnabled && comparison == .uniform { comparison = .original }
            if adjustments.development.printing == nil && comparison == .noPrint { comparison = .original }
            if mode == .original { mode = .portrait }
            if gestureStart != nil && gesturePreview != .idle {
                gesturePreview = .queued
            } else {
                update()
            }
        }
    }
    @Published var mode = Preview.portrait {
        didSet {
            if oldValue != .original { endGesture() }
            peeking = false
            if (oldValue == .mask) != (mode == .mask) { isPreparingMask = engine != nil }
            if mode != .split { comparisonImage = nil }
            if mode != oldValue { update() }
        }
    }
    @Published private(set) var canRetryExport = false
    @Published var error: String? {
        didSet { if error == nil { canRetryExport = false } }
    }
    @Published var saved: URL?
    private var lastExported: Adjustments?
    private var initialAdjustments: Adjustments { Adjustments(radial: !automatic) }
    var hasUnexportedEdits: Bool {
        engine != nil && adjustments != initialAdjustments && adjustments != lastExported
    }
    @Published var zoom = 1.0
    @Published var split = 0.5
    @Published var tool = MaskTool.select {
        didSet { if oldValue != tool { endGesture() } }
    }
    @Published var brushSize = 6.0
    var painting: Bool { mode == .mask && tool != .select }
    @Published private var previous: [Adjustments] = []
    @Published private var next: [Adjustments] = []
    @Published private var gestureStart: Adjustments?
    private enum GesturePreview { case idle, rendering, queued }
    private var gesturePreview = GesturePreview.idle
    private var needsFinalFrame = false
    private var restoring = false
    var canUndo: Bool { !previous.isEmpty && busy == nil && gestureStart == nil }
    var canRedo: Bool { !next.isEmpty && busy == nil && gestureStart == nil }
    var undoTitle: String { previous.last.map { "Undo " + changeName(from: $0, to: adjustments) } ?? "Undo" }
    var redoTitle: String { next.last.map { "Redo " + changeName(from: adjustments, to: $0) } ?? "Redo" }

    private func changeName(from before: Adjustments, to after: Adjustments) -> String {
        func changedOnly<T>(_ key: WritableKeyPath<Adjustments, T>) -> Bool {
            var state = before
            state[keyPath: key] = after[keyPath: key]
            return state == after
        }
        if changedOnly(\.aperture) { return "Aperture" }
        if changedOnly(\.strokes) { return after.strokes.isEmpty ? "Clear Mask" : "Brush Stroke" }
        if changedOnly(\.framing) { return "Crop" }
        if changedOnly(\.development) {
            return before.development.printing != after.development.printing ? "Print" : "Color Adjustments"
        }
        if before.focusPoint != after.focusPoint || before.center != after.center { return "Focus" }
        return "Adjustments"
    }
    private(set) var automatic = false
    private(set) var pending: Task<Void, Never>?

    private func remember(_ state: Adjustments) {
        if previous.count == 50 { previous.removeFirst() }
        previous.append(state)
        next.removeAll()
    }

    func beginGesture() {
        if gestureStart == nil { gestureStart = adjustments }
    }

    func endGesture() {
        guard let start = gestureStart else { return }
        gestureStart = nil
        if start != adjustments { remember(start) }
        if stagedDepth != nil || needsFinalFrame || gesturePreview == .queued { update() }
    }

    func undo() {
        guard canUndo, let state = previous.popLast() else { return }
        next.append(adjustments)
        restore(state)
    }

    func redo() {
        guard canRedo, let state = next.popLast() else { return }
        previous.append(adjustments)
        restore(state)
    }

    private func restore(_ state: Adjustments) {
        restoring = true
        adjustments = state
        restoring = false
    }

    func paint(at point: CGPoint, inverted: Bool = false) {
        guard painting, engine != nil, busy == nil, !isPreparingMask else { return }
        if gestureStart == nil {
            beginGesture()
            let sharp = (tool == .sharp) != inverted
            adjustments.strokes.append(MaskStroke(sharp: sharp, diameter: brushSize / 100, points: [point]))
        } else if let last = adjustments.strokes.indices.last, adjustments.strokes[last].points.last != point {
            adjustments.strokes[last].points.append(point)
        }
    }

    func choose() {
        guard busy == nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.prompt = "Open"
        if panel.runModal() == .OK { load(panel.urls) }
    }

    // SwiftUI delivers files dropped on the Dock icon one at a time.
    func openFromFinder(_ url: URL) {
        incoming.append(url)
        openTask?.cancel()
        openTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }
            let files = incoming
            incoming.removeAll()
            load(files)
        }
    }

    private var pendingExit: (@MainActor () -> Void)?
    private var askingToLeave = false

    func cancelPendingExit() {
        pendingExit = nil
    }

    func exportDidSucceed() {
        guard let resume = pendingExit else { return }
        cancelPendingExit()
        guard !hasUnexportedEdits else { return }
        // Let the save task finish and release its panel before resuming the original command.
        Task { @MainActor [weak self, engine] in
            guard let self, self.engine === engine, self.busy == nil, !self.hasUnexportedEdits else { return }
            resume()
        }
    }

    func mayLeave(_ question: String, afterExport: @escaping @MainActor () -> Void) -> Bool {
        guard busy == nil, !askingToLeave, pendingExit == nil else { return false }
        endGesture()
        guard hasUnexportedEdits else {
            cancelWaitingExport()
            return true
        }
        askingToLeave = true
        defer { askingToLeave = false }
        let alert = NSAlert()
        alert.messageText = question
        alert.informativeText = "Your latest edits haven’t been exported. The original photo will stay unchanged."
        alert.addButton(withTitle: "Keep Editing").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "Export a Copy…")
        alert.addButton(withTitle: "Discard Edits").hasDestructiveAction = true
        switch alert.runModal() {
        case .alertThirdButtonReturn:
            cancelWaitingExport()
            return true
        case .alertSecondButtonReturn:
            cancelWaitingExport()
            pendingExit = afterExport
            export()
            return false
        default: return false
        }
    }

    func load(_ files: [URL], confirmDiscard: (@MainActor () -> Bool)? = nil) {
        guard let last = files.last, files.allSatisfy(\.isFileURL) else {
            error = "Drop an image file from Finder."
            return
        }
        guard busy == nil else {
            error = "Focale is processing a photo. Try again in a moment."
            return
        }
        cancelWaitingExport()
        endGesture()
        if let confirmDiscard {
            guard !hasUnexportedEdits || confirmDiscard() else { return }
        } else {
            guard mayLeave("Open another photo?", afterExport: { [weak self] in self?.load(files) }) else { return }
        }
        let id = UUID()
        openingID = id
        let decoded: @Sendable (CGImage) -> Void = { [weak self] preview in
            Task { @MainActor in
                guard let self, self.openingID == id else { return }
                self.loadingImage = preview
                self.busy = "Finding subject…"
            }
        }
        process(
            "Opening photo…",
            work: {
                // Keep loading the batch if the first file is unreadable.
                for candidate in files.dropLast() {
                    if let photo = try? PortraitEngine(url: candidate, onDecoded: decoded) {
                        return (candidate, photo, photo.hasSubject)
                    }
                }
                let photo = try PortraitEngine(url: last, onDecoded: decoded)
                return (last, photo, photo.hasSubject)
            },
            done: { reference, photo, automatic in
                self.openingID = nil
                self.loadingImage = nil
                self.analysis?.cancel()
                self.pending?.cancel()
                self.focusHint = nil
                self.stagedDepth = nil
                self.cancelWaitingExport()
                self.gestureStart = nil
                self.comparisonImage = nil
                self.showBlur = false
                self.showClipping = false
                self.peeking = false
                self.file = reference
                self.batch = files.count > 1 ? files : []
                self.saved = nil
                self.lastExported = nil
                self.engine = photo
                self.automatic = automatic
                self.referenceImage = photo.original
                self.clippingImage = nil
                self.image = photo.original
                self.zoom = 1
                self.split = 0.5
                self.mode = .portrait
                self.isPreparingMask = false
                self.tool = .select
                self.previous.removeAll()
                self.next.removeAll()
                self.restore(self.initialAdjustments)
                self.startAnalysis(photo, url: reference)
            },
            failure: { error in
                self.openingID = nil
                self.loadingImage = nil
                self.error = "Couldn’t open \(last.lastPathComponent).\n\(error.localizedDescription)"
            })
    }

    func retryDepth() {
        guard let file, let engine, !depthLoading, !depthAvailable, busy == nil else { return }
        startAnalysis(engine, url: file)
    }

    private func startAnalysis(_ photo: PortraitEngine, url: URL) {
        depthLoading = true
        depthAvailable = false
        analysis = Task { [weak self] in
            let result = await DepthAnalyzer.shared.analyze(url: url, image: photo.original)
            guard !Task.isCancelled, let self, self.engine === photo else { return }
            stagedDepth = result
            if gestureStart == nil { update() }
        }
    }

    private func exportTarget(for size: CGSize) -> CGSize? {
        guard busy == nil, engine != nil else {
            cancelPendingExit()
            return nil
        }
        guard let target = try? options.target(for: size) else {
            if mode == .original || mode == .mask { mode = .portrait }
            inspectorVisible = true
            exportValidationRequest += 1
            cancelPendingExit()
            return nil
        }
        return target
    }

    private func settingsForExport(_ request: ExportRequest) -> Adjustments? {
        guard !waitingForExport, exportTarget(for: displayedSize) != nil else { return nil }
        var settings = adjustments
        guard settings.needsExportDepth && depthLoading else { return settings }
        let alert = NSAlert()
        alert.messageText = "Focale is still analyzing depth"
        alert.informativeText =
            "Wait to preview the result or export without depth. Without a depth map, the flash follows the selection and the blur stays uniform."
        alert.addButton(withTitle: "Wait for Depth")
        alert.addButton(withTitle: "Export Without Depth")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            waitingExport = (UUID(), request)
            if !depthLoading { confirmWhenReady() }
            return nil
        case .alertSecondButtonReturn:
            settings.depthEnabled = false
            settings.flashUsesDepth = false
            return settings
        default:
            cancelPendingExit()
            return nil
        }
    }

    func cancelWaitingExport() {
        guard waitingForExport else { return }
        waitingExport = nil
        cancelPendingExit()
    }

    private func confirmWhenReady() {
        guard let queued = waitingExport, !depthLoading else { return }
        Task { [weak self, engine] in
            await self?.pending?.value
            guard let self, self.waitingExport?.id == queued.id else { return }
            guard self.engine === engine, self.busy == nil, self.error == nil else {
                self.cancelWaitingExport()
                return
            }
            let alert = NSAlert()
            alert.messageText = self.depthAvailable ? "Depth is ready" : "Depth is unavailable"
            alert.informativeText =
                self.depthAvailable
                ? "Continue with the current edits?"
                : "This photo will use uniform blur and mask-based flash where needed. Continue with the current edits?"
            alert.addButton(withTitle: "Continue to Export")
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            let response = alert.runModal()
            guard self.waitingExport?.id == queued.id else { return }
            guard response == .alertFirstButtonReturn else {
                self.cancelWaitingExport()
                return
            }
            self.waitingExport = nil
            if queued.request == .copy { self.export() } else { self.exportBatch() }
        }
    }

    func exportBatch() {
        guard let settings = settingsForExport(.batch) else { return }
        var files = batch
        if files.isEmpty {
            let photos = NSOpenPanel()
            photos.allowedContentTypes = [.image]
            photos.allowsMultipleSelection = true
            photos.prompt = "Use These Photos"
            photos.message = "Look applies to all photos. Crop, mask and focus stay on the reference."
            guard photos.runModal() == .OK, !photos.urls.isEmpty else {
                cancelPendingExit()
                return
            }
            files = photos.urls
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        let count = files.count == 1 ? "one photo" : "\(files.count) photos"
        panel.message =
            "Export \(count) as \(jpeg ? "JPEG" : "PNG") to the selected folder. "
            + "Look applies to all photos. Crop, mask and focus stay on the reference. Existing files will be preserved."
        guard panel.runModal() == .OK, let folder = panel.url else {
            cancelPendingExit()
            return
        }
        startBatch(files, to: folder, using: settings)
    }

    func startBatch(_ files: [URL], to folder: URL, using snapshot: Adjustments? = nil) {
        guard !files.isEmpty else {
            cancelPendingExit()
            return
        }
        guard exportTarget(for: displayedSize) != nil else { return }
        let settings = snapshot ?? adjustments
        let skippedBlurDepth = adjustments.usesDepth && !settings.usesDepth
        let skippedFlashDepth =
            adjustments.development.needsFlash && adjustments.flashUsesDepth && !settings.flashUsesDepth
        let reference = file
        let referenceEngine = engine
        let output = options
        saved = nil
        exportStopped = false
        batchFolder = nil
        batchReport = nil
        busy = "Preparing batch…"
        batchTask = Task {
            var result = await BatchExport.run(
                files: files, directory: folder, settings: settings, options: output,
                reference: reference, referenceEngine: referenceEngine
            ) { index, name, saved in
                guard !self.isStopping else { return }
                self.batchIndex = index
                self.busy = "Processing \(index) of \(files.count) · \(saved) saved · \(name)"
            }
            batchIndex = 0
            if result.exportedReference { lastExported = settings }
            busy = nil
            batchTask = nil
            batchFolder = result.exported > 0 ? folder : nil
            if skippedBlurDepth { result.fallbacks = result.exported }
            if skippedFlashDepth { result.flashFallbacks = result.exported }
            batchReport = result.report
            if result.cancelled || !result.failures.isEmpty { cancelPendingExit() }
            if stagedDepth != nil || needsFinalFrame { update() }
        }
    }

    func stopExport() {
        guard canStop, !isStopping else { return }
        batchTask?.cancel()
        saveTask?.cancel()
        busy = "Stopping…"
    }

    func reset() {
        guard engine != nil, busy == nil else { return }
        mode = .portrait
        tool = .select
        adjustments = initialAdjustments
    }

    func dismissFocusHint() {
        focusHint = nil
    }

    func useRadialFocusHere() {
        guard let point = focusHint, busy == nil, mode != .original, mode != .split, !peeking, !isPreparingMask
        else { return }
        focusHint = nil
        var selected = adjustments
        selected.radial = true
        selected.center = point
        adjustments = selected
    }

    func focus(_ point: CGPoint, onSelection: ((Bool) -> Void)? = nil) {
        guard let engine, busy == nil, mode != .original, mode != .split, !peeking, !isPreparingMask else { return }
        if focusHint != nil { dismissFocusHint() }
        if adjustments.radial {
            adjustments.center = point
            return
        }
        process(
            "Selecting subject…", work: { try engine.select(at: point) },
            done: { id in
                guard self.engine === engine else { return }
                var selected = self.adjustments
                selected.subjectID = id
                selected.focusPoint = point
                self.adjustments = selected
                onSelection?(true)
            },
            failure: { _ in
                guard self.engine === engine else { return }
                self.focusHint = point
                onSelection?(false)
            })
    }

    private func process<T: Sendable>(
        _ label: String, work: @escaping @PhotoProcessing @Sendable () throws -> T,
        done: @escaping (T) -> Void, failure: ((Error) -> Void)? = nil
    ) {
        guard busy == nil else { return }
        busy = label
        Task {
            do {
                let value = try await work()
                done(value)
                busy = nil
                update()
            } catch {
                busy = nil
                if let failure { failure(error) } else { self.error = error.localizedDescription }
                if stagedDepth != nil || needsFinalFrame { update() }
            }
        }
    }

    private func update() {
        guard let engine else { return }
        // The export shortcut can fire before the slider is released.
        guard busy == nil else {
            needsFinalFrame = true
            return
        }
        pending?.cancel()
        let result = gestureStart == nil ? stagedDepth : nil
        let interactive = gestureStart != nil && mode != .mask && zoom == 1
        needsFinalFrame = interactive
        gesturePreview = gestureStart == nil ? .idle : .rendering
        pending = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            // Show every completed preview during a gesture. If slider events
            // outpace rendering, start the next preview with the latest settings.
            repeat {
                if gesturePreview == .queued { gesturePreview = .rendering }
                await renderPreview(engine, depth: result, interactive: interactive)
            } while !Task.isCancelled && gesturePreview == .queued
            if !Task.isCancelled { gesturePreview = .idle }
        }
    }

    private func renderPreview(_ engine: PortraitEngine, depth result: DepthAnalyzer.Result?, interactive: Bool) async {
        let mask = mode == .mask
        let intensity = mask && showBlur
        let compare = mode == .split ? comparison : .original
        let clipping = showClipping && !mask && mode != .original
        var settings = adjustments
        // Defer new depth estimates until the gesture ends to keep the preview stable.
        if !depthAvailable && result == nil {
            settings.depthEnabled = false
            settings.flashUsesDepth = false
        }
        do {
            let (frame, left, available) = try await engine.preview(
                settings, depth: result, mask: mask, intensity: intensity, compare: compare,
                interactive: interactive)
            let reference = try await engine.originalView(settings.framing)
            let warning = clipping ? try await engine.clipped(frame) : nil
            guard !Task.isCancelled, self.engine === engine else { return }
            referenceImage = reference
            clippingImage = warning
            image = frame
            isPreparingMask = false
            comparisonImage = left
            if let result {
                switch result {
                case .embedded: embedded = true
                case .estimated: embedded = false
                case .unavailable: break
                }
                // A successful retry changes the picture made with fallback blur or flash.
                if available && !depthAvailable && lastExported?.needsExportDepth == true { lastExported = nil }
                depthAvailable = available
                depthLoading = false
                stagedDepth = nil
                confirmWhenReady()
            }
        } catch {
            guard !Task.isCancelled, self.engine === engine else { return }
            self.error = error.localizedDescription
            cancelWaitingExport()
            if isPreparingMask {
                isPreparingMask = false
                image = referenceImage
                if mode == .mask { mode = .portrait }
            }
            if result != nil {
                stagedDepth = nil
                depthAvailable = false
                depthLoading = false
            }
        }
    }

    func export() {
        guard let file else {
            cancelPendingExit()
            return
        }
        guard let settings = settingsForExport(.copy) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [jpeg ? .jpeg : .png]
        panel.nameFieldStringValue =
            file.deletingPathExtension().lastPathComponent
            + (jpeg ? " - Portrait.jpg" : " - Portrait.png")
        panel.directoryURL = file.deletingLastPathComponent()
        panel.title = "Export a Copy"
        panel.prompt = "Export"
        guard panel.runModal() == .OK, let destination = panel.url else {
            cancelPendingExit()
            return
        }
        save(to: destination, using: settings)
    }

    func save(to destination: URL, using snapshot: Adjustments? = nil) {
        guard let engine else {
            cancelPendingExit()
            return
        }
        let values = snapshot ?? adjustments
        let size = values.framing.size(for: engine.size)
        guard let target = exportTarget(for: size) else { return }
        let enlarged = target.width > size.width || target.height > size.height
        let withoutDepth = adjustments.needsExportDepth && (!values.needsExportDepth || !depthAvailable)
        let output = options
        let originals = batch
        saved = nil
        exportStopped = false
        busy = output.ai && enlarged ? "Upscaling photo…" : "Exporting photo…"
        saveTask = Task {
            var didSave = false
            defer {
                busy = nil
                saveTask = nil
                if stagedDepth != nil || needsFinalFrame { update() }
                if didSave { exportDidSucceed() } else { cancelPendingExit() }
            }
            do {
                try await engine.export(values, to: destination, options: output, protecting: originals)
                // A stop requested after the atomic write must not hide a completed copy.
                didSave = true
                lastExported = values
                savedWithoutDepth = withoutDepth
                saved = destination
            } catch is CancellationError {
                exportStopped = true
            } catch {
                canRetryExport = true
                self.error = "Couldn’t save \(destination.lastPathComponent).\n\(error.localizedDescription)"
            }
        }
    }
}

extension Adjustments {
    var usesDepth: Bool { portraitEnabled && depthEnabled && progression > 0 }
    var needsExportDepth: Bool { usesDepth || (flashUsesDepth && development.needsFlash) }
}

extension PortraitEngine {
    fileprivate func preview(
        _ settings: Adjustments, depth: DepthAnalyzer.Result?, mask: Bool, intensity: Bool, compare: Comparison,
        interactive: Bool
    ) throws -> (CGImage, CGImage?, Bool) {
        try Task.checkCancellation()
        if let depth { depthMap = depth.map }
        func pair(_ values: Adjustments) throws -> (CGImage, CGImage?, Bool) {
            let frame = try render(values, showMask: mask, showBlur: intensity, interactive: interactive)
            var left = values
            switch compare {
            case .original: return (frame, nil, depthMap != nil)
            case .uniform: left.depthEnabled = false
            case .noProfile: left.development = values.development.withoutProfile
            case .noPrint: left.development.printing = nil
            }
            if left == values { return (frame, frame, depthMap != nil) }
            try Task.checkCancellation()
            return (frame, try render(left, interactive: interactive), depthMap != nil)
        }
        do {
            return try pair(settings)
        } catch {
            guard depth != nil else { throw error }
            try Task.checkCancellation()
            depthMap = nil
            return try pair(settings)
        }
    }
}
