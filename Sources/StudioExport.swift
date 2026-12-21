import SwiftUI

extension Editor {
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
    let session: InspectorSession
    let scroll: ScrollViewProxy
    @FocusState private var longEdgeFocused: Bool
    @AccessibilityFocusState private var longEdgeAccessible: Bool

    private var waitingForDepth: Bool {
        editor.depthLoading && (editor.adjustments.usesDepth || editor.adjustments.development.needsFlash)
    }

    var body: some View {
        let size = Result { try editor.options.target(for: editor.displayedSize) }
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label("Format", systemImage: "photo").font(.headline)
                Spacer()
                Picker("Export Format", selection: $editor.options.jpeg) {
                    Text("JPEG").tag(true)
                    Text("PNG").tag(false)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 132)
            }
            if editor.options.jpeg {
                StudioSlider(
                    label: "Quality", value: $editor.options.quality,
                    range: 1...100, reset: ExportOptions().quality)
            } else {
                note("PNG preserves transparency and all image detail.")
            }
            Divider()
            HStack {
                Label("Size", systemImage: "arrow.up.left.and.arrow.down.right").font(.headline)
                Spacer()
                Picker("Export Size", selection: $editor.options.scale) {
                    ForEach(ExportScale.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(width: 148)
            }
            if editor.options.scale == .custom || (try? size.get()) == nil {
                VStack(alignment: .leading, spacing: 6) {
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
                .onChange(of: editor.exportValidationRequest, initial: true) { _, request in
                    guard case .failure(let error) = size else { return }
                    session.focusedExportRequest = request
                    scroll.scrollTo("longEdge", anchor: .center)
                    longEdgeFocused = true
                    longEdgeAccessible = true
                    AccessibilityNotification.Announcement(error.localizedDescription).post()
                }
            }
            HStack {
                Text("Cropped Size")
                Spacer()
                Text(editor.displayedSize.pixels).monospacedDigit()
            }.font(.callout).foregroundStyle(.secondary)
            if editor.options.scale != .original {
                enlargement
            }
            StudioSlider(
                label: "Output Sharpness", value: $editor.options.sharpness,
                range: 0...100, reset: ExportOptions().sharpness)
            Divider()
            Button(action: editor.showLoupe) {
                Label("100% Loupe", systemImage: "plus.magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .disabled(waitingForDepth || (try? size.get()) == nil)
            .help("Inspect details at the export size")
            if waitingForDepth {
                note("The loupe will be available after depth analysis.")
            }
            if editor.batch.count > 1 {
                note("Look applies to all photos. Crop, mask and focus stay on the reference.")
            }
        }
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
        VStack(alignment: .leading, spacing: 8) {
            Text("Upscaling").font(.headline)
            Picker("Upscaling", selection: $editor.options.ai) {
                Text("Faithful").tag(false)
                Text("On-Device AI").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            if !editor.enlarging {
                note("Upscaling applies only to photos you enlarge.")
            } else if editor.options.ai {
                note("AI can change textures. Check faces with the loupe before exporting.")
            } else {
                note("Faithful enlarges your photo without generating new details.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct StudioOutputBar: View {
    @ObservedObject var editor: Editor
    let showingExport: Bool
    let openExport: () -> Void

    private var format: String {
        let type = editor.options.jpeg ? "JPEG" : "PNG"
        return editor.enlarging && editor.options.ai ? type + " · AI" : type
    }

    var body: some View {
        let size = Result { try editor.options.target(for: editor.displayedSize) }
        VStack(alignment: .leading, spacing: 10) {
            if showingExport {
                if case .success(let target) = size {
                    let megapixels = Double(target.width * target.height / 1_000_000).formatted(
                        .number.locale(Locale(identifier: "en_US")).precision(.fractionLength(1)))
                    HStack {
                        Text(target.pixels).monospacedDigit().font(.headline)
                        Spacer()
                        Text("\(megapixels) MP")
                            .foregroundStyle(.secondary)
                    }
                }
                Button(action: editor.export) {
                    if case .failure = size {
                        Label("Check Export Size", systemImage: "exclamationmark.triangle")
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Export a Copy…", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(editor.waitingForExport)
            } else {
                Button(action: openExport) {
                    HStack {
                        switch size {
                        case .success(let target):
                            Text(format).fontWeight(.medium)
                            Spacer()
                            Text(target.pixels).monospacedDigit().foregroundStyle(.secondary)
                        case .failure:
                            Label("Check Export Size", systemImage: "exclamationmark.triangle")
                            Spacer()
                        }
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Change export options")
            }
            if editor.batch.count > 1 || showingExport {
                Button(action: editor.exportBatch) {
                    Label(batchTitle, systemImage: "square.stack").frame(maxWidth: .infinity)
                }.help("Export a batch with these settings (⇧⌘S)")
                    .disabled(editor.waitingForExport)
            }
        }
    }

    private var batchTitle: String {
        editor.batch.count > 1 ? "Export \(editor.batch.count) Photos…" : "Export Batch…"
    }
}
