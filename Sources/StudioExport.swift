import SwiftUI

extension Editor {
    fileprivate var excludesReference: Bool { exportAll && !outputIncludesReference }
    fileprivate var outputSize: Result<CGSize?, Error> {
        Result { try options.plannedSize(for: excludesReference ? nil : displayedSize) }
    }

    fileprivate var enlarging: Bool {
        switch options.scale {
        case .original: false
        case .double, .quadruple: true
        case .custom: CGFloat(options.longEdge) > max(displayedSize.width, displayedSize.height)
        }
    }
}

extension CGSize {
    fileprivate var pixels: String { "\(Int(width)) × \(Int(height)) px" }
}

struct StudioExport: View {
    @ObservedObject var editor: Editor
    let scroll: ScrollViewProxy
    @FocusState private var longEdgeFocused: Bool
    @AccessibilityFocusState private var longEdgeAccessible: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            scope
            Divider()
            formatControls
            Divider()
            sizeControls
        }
        .disabled(!editor.canExport)
    }

    private var formatControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Format").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                InspectorSegments(
                    title: "Export Format", selection: $editor.options.jpeg,
                    options: [(true, "JPEG"), (false, "PNG")]
                ).frame(width: 148)
            }
            if editor.options.jpeg {
                StudioSlider(
                    label: "Quality", value: $editor.options.quality,
                    range: 1...100, reset: ExportOptions().quality)
            } else {
                note("Lossless with transparency.")
            }
        }
    }

    private var sizeControls: some View {
        let size = editor.outputSize
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Size").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Picker("Export Size", selection: $editor.options.scale) {
                    ForEach(ExportScale.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(width: 148, alignment: .trailing)
                    .help("Original keeps the pixel dimensions of your crop.")
            }
            if editor.options.scale == .custom || (!editor.excludesReference && (try? size.get()) == nil) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Long Edge")
                        Spacer()
                        TextField("Pixels", text: longEdgeText)
                            .accessibilityLabel("Long edge in pixels")
                            .focused($longEdgeFocused)
                            .accessibilityFocused($longEdgeAccessible)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 84).multilineTextAlignment(.trailing)
                            .help("Enter 1 to 16,384 pixels")
                        Text("px").foregroundStyle(.secondary)
                    }
                    if case .failure(let error) = size {
                        Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .id("longEdge")
                .onChange(of: editor.exportValidationRequest, initial: true) {
                    guard case .failure(let error) = size else { return }
                    scroll.scrollTo("longEdge", anchor: .center)
                    longEdgeFocused = true
                    longEdgeAccessible = true
                    AccessibilityNotification.Announcement(error.localizedDescription).post()
                }
            }
            if editor.options.scale != .original {
                if !editor.excludesReference {
                    LabeledContent("Cropped Size", value: editor.displayedSize.pixels)
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
                if editor.enlarging || editor.exportAll { enlargement }
            }
            StudioSlider(
                label: "Output Sharpness", value: $editor.options.sharpness,
                range: 0...100, reset: ExportOptions().sharpness)
        }
    }

    private var scope: some View {
        let files = editor.outputFiles
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Export").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(files.isEmpty ? "Choose Photos…" : "Change Photos…", action: editor.chooseOutputFiles)
                    .help("Choose photos for a batch without changing the open photo")
            }
            if !files.isEmpty {
                InspectorSegments(
                    title: "Export Scope", selection: $editor.exportAll,
                    options: [
                        (false, "This Photo"),
                        (true, files.count == 1 ? "Selected Photo" : "All \(files.count) Photos"),
                    ]
                )
                .help("Save a copy of the open photo or apply the look to the selected photos")
            }
            if let file = editor.file { filename(file, label: editor.exportAll ? "Reference" : "Edited Photo") }
            if editor.excludesReference {
                Label("Reference not included", systemImage: "info.circle").font(.callout.weight(.medium))
                if files.count == 1, let file = files.first { filename(file, label: "Selected") }
                note("Focale applies the look, finds each subject and keeps each photo’s framing.")
            } else if editor.exportAll && files.count > 1 {
                note("Only the reference keeps its crop, mask and focus point. All photos get the look.")
            }
        }
    }

    private func filename(_ file: URL, label: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).fixedSize()
            Spacer(minLength: 8)
            Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle).help(file.lastPathComponent)
        }
        .font(.callout).accessibilityElement(children: .combine)
    }

    private var longEdgeText: Binding<String> {
        Binding(
            get: {
                // An oversized preset stays selected until the user actually edits its long edge.
                let edge = max(editor.displayedSize.width, editor.displayedSize.height)
                switch editor.options.scale {
                case .double: return String(Int(edge * 2))
                case .quadruple: return String(Int(edge * 4))
                case .original: return String(Int(edge))
                case .custom: return editor.options.longEdge > 0 ? String(editor.options.longEdge) : ""
                }
            },
            set: { text in
                let digits = text.filter { !$0.isWhitespace }
                editor.options.scale = .custom
                editor.options.longEdge = max(0, Int(digits) ?? 0)
            })
    }

    private var enlargement: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Upscaling").font(.headline).accessibilityAddTraits(.isHeader)
            InspectorSegments(
                title: "Upscaling", selection: $editor.options.ai,
                options: [(false, "Faithful"), (true, "On-Device AI")])
            if editor.options.ai {
                note(
                    editor.exportAll
                        ? "AI can change faces and lettering in enlarged photos."
                        : "AI can change faces and lettering. Check them with the loupe.")
            } else {
                note("Faithful enlarges photos using existing pixels.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ExportFooter: View {
    @ObservedObject var editor: Editor

    private var waitingForDepth: Bool {
        editor.depthLoading && (editor.adjustments.usesDepth || editor.adjustments.development.needsFlash)
    }

    private var format: String {
        let type = editor.options.jpeg ? "JPEG · \(Int(editor.options.quality.rounded()))%" : "PNG"
        return (editor.excludesReference ? editor.options.scale != .original : editor.enlarging) && editor.options.ai
            ? type + " · AI" : type
    }

    private var title: String {
        guard editor.exportAll else { return "Export 1 Copy…" }
        let count = editor.outputFiles.count
        return count == 1 ? "Export 1 Photo…" : "Export \(count) Photos…"
    }

    var body: some View {
        let size = editor.outputSize
        VStack(alignment: .leading, spacing: 14) {
            if case .success(let target?) = size {
                let megapixels = Double(target.width * target.height / 1_000_000).formatted(
                    .number.precision(.fractionLength(1)))
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(target.pixels).monospacedDigit().font(.headline)
                            .accessibilityLabel("\(editor.exportAll ? "Reference" : "Output") \(target.pixels)")
                        Text("\(format) · \(megapixels) MP").font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("100% Loupe", systemImage: "plus.magnifyingglass", action: editor.showLoupe)
                        .fixedSize().disabled(!editor.canExport || waitingForDepth)
                        .help("Inspect the reference at the export size")
                }
                if editor.exportAll && editor.outputFiles.count > 1 {
                    Text("Reference size shown. Other sizes may vary.").font(.callout).foregroundStyle(.secondary)
                }
                if waitingForDepth {
                    Text("The loupe is available after depth analysis.").font(.callout).foregroundStyle(.secondary)
                }
            } else if case .success(nil) = size {
                Text(format).font(.headline)
                Text("Size is checked for each selected photo.").font(.callout).foregroundStyle(.secondary)
            }
            Button {
                if editor.exportAll { editor.exportBatch() } else { editor.export() }
            } label: {
                if case .failure = size {
                    Label("Check Export Size", systemImage: "exclamationmark.triangle").frame(maxWidth: .infinity)
                } else {
                    Text(title).frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .disabled(!editor.canExport)
        }
    }
}
