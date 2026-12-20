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
    case noProfile = "No Profile"
    case noPrint = "No Print"
}

enum MaskTool: String, CaseIterable {
    case select = "Select"
    case sharp = "Sharp"
    case blur = "Blur"
}

@MainActor
final class Editor: ObservableObject {
    @Published private(set) var engine: PortraitEngine?
    @Published private(set) var image: CGImage?
    @Published private(set) var loadingImage: CGImage?
    private var openingID: UUID?
    @Published private(set) var file: URL?
    @Published private(set) var batch: [URL] = []
    @Published private(set) var batchIndex = 0
    @Published private(set) var batchFolder: URL?
    @Published var batchReport: String?
    private var batchTask: Task<Void, Never>?
    @Published private var saveTask: Task<Void, Never>?
    var canStop: Bool { saveTask != nil || batchIndex > 0 }
    private var incoming: [URL] = []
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
    @Published private(set) var focusHint: String?
    private var hintTask: Task<Void, Never>?
    private(set) var analysis: Task<Void, Never>?
    private var stagedDepth: DepthAnalyzer.Result?
    private var embedded = false
    private enum ExportRequest { case copy, batch }
    private var waitingExport: ExportRequest?

    var depthStatus: String {
        if !adjustments.portraitEnabled { return "Blur off" }
        guard adjustments.usesDepth else { return "Uniform Blur" }
        if depthLoading { return "Analyzing depth…" }
        if !depthAvailable { return "Depth unavailable · Uniform Blur" }
        return embedded ? "Embedded depth" : "Depth estimated on this Mac"
    }

    @Published var adjustments = Adjustments() {
        didSet {
            guard adjustments != oldValue else { return }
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
            if (oldValue == .mask) != (mode == .mask) { image = engine?.original }
            if mode != .split { comparisonImage = nil }
            if mode != oldValue { update() }
        }
    }
    @Published var error: String?
    @Published var saved: URL?
    @Published var zoom = 1.0
    @Published var split = 0.5
    @Published var tool = MaskTool.select {
        didSet { if oldValue != tool { endGesture() } }
    }
    @Published var brushSize = 6.0
    var painting: Bool { mode == .mask && tool != .select }
    @Published private var previous: [Adjustments] = []
    @Published private var next: [Adjustments] = []
    private var gestureStart: Adjustments?
    private enum GesturePreview { case idle, rendering, queued }
    private var gesturePreview = GesturePreview.idle
    private var needsFinalFrame = false
    private var restoring = false
    var canUndo: Bool { !previous.isEmpty && busy == nil }
    var canRedo: Bool { !next.isEmpty && busy == nil }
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
        guard canUndo, gestureStart == nil, let state = previous.popLast() else { return }
        next.append(adjustments)
        restore(state)
    }

    func redo() {
        guard canRedo, gestureStart == nil, let state = next.popLast() else { return }
        previous.append(adjustments)
        restore(state)
    }

    private func restore(_ state: Adjustments) {
        restoring = true
        adjustments = state
        restoring = false
    }

    func paint(at point: CGPoint, inverted: Bool = false) {
        guard painting, engine != nil, busy == nil else { return }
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

    func load(_ files: [URL]) {
        guard let last = files.last, files.allSatisfy(\.isFileURL) else {
            error = "Drop an image file from Finder."
            return
        }
        guard busy == nil else {
            error = "Focale is processing a photo. Try again in a moment."
            return
        }
        let id = UUID()
        openingID = id
        let decoded: @Sendable (CGImage) -> Void = { [weak self] preview in
            Task { @MainActor in
                guard let self, self.openingID == id else { return }
                self.loadingImage = preview
            }
        }
        process(
            "Analyzing photo…",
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
                self.hintTask?.cancel()
                self.focusHint = nil
                self.stagedDepth = nil
                self.waitingExport = nil
                self.gestureStart = nil
                self.comparisonImage = nil
                self.showBlur = false
                self.showClipping = false
                self.peeking = false
                self.file = reference
                self.batch = files.count > 1 ? files : []
                self.saved = nil
                self.engine = photo
                self.automatic = automatic
                self.referenceImage = photo.original
                self.clippingImage = nil
                self.image = photo.original
                self.zoom = 1
                self.split = 0.5
                self.mode = .portrait
                self.tool = .select
                self.previous.removeAll()
                self.next.removeAll()
                self.restore(Adjustments(radial: !automatic))
                self.startAnalysis(photo, url: reference)
            },
            failure: { error in
                self.openingID = nil
                self.loadingImage = nil
                self.error = error.localizedDescription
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

    private func settingsForExport(_ request: ExportRequest) -> Adjustments? {
        var settings = adjustments
        guard (settings.usesDepth || settings.development.needsFlash) && depthLoading else { return settings }
        let alert = NSAlert()
        alert.messageText = "Focale is still analyzing depth"
        alert.informativeText =
            "Wait to preview the result or export without depth. Without a depth map, the flash follows the selection and the blur stays uniform."
        alert.addButton(withTitle: "Wait for Depth")
        alert.addButton(withTitle: "Export Without Depth")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            waitingExport = request
            if !depthLoading { confirmWhenReady() }
            return nil
        case .alertSecondButtonReturn:
            settings.depthEnabled = false
            settings.flashUsesDepth = false
            return settings
        default: return nil
        }
    }

    private func confirmWhenReady() {
        guard let request = waitingExport, busy == nil, !depthLoading else { return }
        waitingExport = nil
        mode = .portrait
        Task { [weak self, engine] in
            await self?.pending?.value
            guard let self, self.engine === engine, self.busy == nil, self.error == nil else { return }
            if request == .copy { self.export() } else { self.exportBatch() }
        }
    }

    func exportBatch() {
        guard options.scale != .custom || (1...16384).contains(options.longEdge) else {
            error = ExportOptions.SizeError.invalid.localizedDescription
            return
        }
        guard busy == nil, let settings = settingsForExport(.batch) else { return }
        var files = batch
        if files.isEmpty {
            let photos = NSOpenPanel()
            photos.allowedContentTypes = [.image]
            photos.allowsMultipleSelection = true
            photos.prompt = "Use These Photos"
            photos.message =
                "Focale will apply your settings and detect each subject. Brush strokes apply only to the open photo."
            guard photos.runModal() == .OK else { return }
            files = photos.urls
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        let count = files.count == 1 ? "one photo" : "\(files.count) photos"
        panel.message =
            "Export \(count) as \(jpeg ? "JPEG" : "PNG"). Cropping, selection, and brush strokes apply only to the open photo. Existing files will be preserved."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        startBatch(files, to: folder, using: settings)
    }

    func startBatch(_ files: [URL], to folder: URL, using snapshot: Adjustments? = nil) {
        guard busy == nil, !files.isEmpty else { return }
        let settings = snapshot ?? adjustments
        let reference = file
        let referenceEngine = engine
        let output = options
        saved = nil
        busy = "Preparing batch…"
        batchTask = Task {
            let result = await BatchExport.run(
                files: files, directory: folder, settings: settings, options: output,
                reference: reference, referenceEngine: referenceEngine
            ) { index, name in
                self.batchIndex = index
                self.busy = "\(index) of \(files.count) · \(name)"
            }
            batchIndex = 0
            busy = nil
            batchTask = nil
            batchFolder = result.exported > 0 ? folder : nil
            let title = result.cancelled ? "Export canceled" : "Export complete"
            let failures =
                result.failures.isEmpty
                ? "" : "\n\nFailures (\(result.failures.count))\n" + result.failures.prefix(5).joined(separator: "\n")
            let fallback = result.fallbacks == 0 ? "" : "\nDepth unavailable, using uniform blur · \(result.fallbacks)"
            batchReport = "\(title) · \(result.exported) of \(files.count)\(fallback)\(failures)"
            if stagedDepth != nil || needsFinalFrame { update() }
        }
    }

    func stopExport() {
        batchTask?.cancel()
        saveTask?.cancel()
    }

    func reset() {
        guard engine != nil, busy == nil else { return }
        mode = .portrait
        tool = .select
        adjustments = Adjustments(radial: !automatic)
    }

    func focus(_ point: CGPoint) {
        guard let engine, busy == nil, mode != .original, mode != .split, !peeking else { return }
        hintTask?.cancel()
        focusHint = nil
        if adjustments.radial {
            adjustments.center = point
            return
        }
        process(
            "Selecting subject…", work: { try engine.select(at: point) },
            done: { id in
                var selected = self.adjustments
                selected.subjectID = id
                selected.focusPoint = point
                self.adjustments = selected
            },
            failure: { [self] _ in
                self.focusHint = "No subject here. Try radial focus."
                self.hintTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(3))
                    if !Task.isCancelled { self?.focusHint = nil }
                }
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
            comparisonImage = left
            if let result {
                switch result {
                case .embedded: embedded = true
                case .estimated: embedded = false
                case .unavailable: break
                }
                depthAvailable = available
                depthLoading = false
                stagedDepth = nil
                confirmWhenReady()
            }
        } catch {
            guard !Task.isCancelled, self.engine === engine else { return }
            self.error = error.localizedDescription
            waitingExport = nil
            if result != nil {
                stagedDepth = nil
                depthAvailable = false
                depthLoading = false
            }
        }
    }

    func export() {
        guard let file, engine != nil, busy == nil, let settings = settingsForExport(.copy) else { return }
        do { _ = try options.target(for: displayedSize) } catch {
            self.error = error.localizedDescription
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [jpeg ? .jpeg : .png]
        panel.nameFieldStringValue =
            file.deletingPathExtension().lastPathComponent
            + (jpeg ? " - Portrait.jpg" : " - Portrait.png")
        panel.directoryURL = file.deletingLastPathComponent()
        panel.title = "Export a Copy"
        panel.prompt = "Export"
        if panel.runModal() == .OK, let destination = panel.url { save(to: destination, using: settings) }
    }

    func save(to destination: URL, using snapshot: Adjustments? = nil) {
        guard let engine, busy == nil else { return }
        let values = snapshot ?? adjustments
        let output = options
        let originals = batch
        saved = nil
        busy = output.ai && output.scale != .original ? "Upscaling photo…" : "Exporting photo…"
        saveTask = Task {
            defer {
                busy = nil
                saveTask = nil
                if stagedDepth != nil || needsFinalFrame { update() }
            }
            do {
                try await engine.export(values, to: destination, options: output, protecting: originals)
                saved = destination
            } catch is CancellationError {
                // The atomic write has not started yet.
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

extension Adjustments {
    var usesDepth: Bool { portraitEnabled && depthEnabled && progression > 0 }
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
