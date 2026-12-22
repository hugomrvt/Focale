import SwiftUI

enum AdjustmentGroup: String, CaseIterable {
    case crop = "Crop"
    case light = "Light"
    case color = "Color"
    case curve = "Luminance Curve"
    case detail = "Detail"
    case optics = "Optics"
    case film = "Film Effects"
    case flash = "Flash"

    // A group reset is one edit. Flash uses a relative offset from the current camera.
    func resetting(_ current: Adjustments) -> Adjustments {
        var next = current
        let paths: [WritableKeyPath<Development, Double>]
        switch self {
        case .crop:
            next.framing = Framing()
            return next
        case .curve:
            next.development.curve = Development().curve
            return next
        case .light: paths = [\.exposure, \.contrast, \.highlights, \.shadows, \.whites, \.blacks]
        case .color: paths = [\.temperature, \.tint, \.saturation, \.vibrance, \.shadowTone, \.highlightTone]
        case .detail: paths = [\.sharpen, \.texture, \.clarity, \.noiseReduction]
        case .optics: paths = [\.vignette, \.edgeSoftness, \.aberration]
        case .film: paths = [\.grain, \.grainSize, \.grainStructure, \.bloom, \.halation, \.glare, \.leak]
        case .flash: paths = [\.flash, \.flashDistance, \.flashFalloff]
        }
        let defaults = Development()
        for path in paths { next.development[keyPath: path] = defaults[keyPath: path] }
        return next
    }
}

struct StudioControls: View {
    @ObservedObject var editor: Editor
    @Bindable var session: InspectorSession

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let image = editor.image {
                StudioHistogram(image: image, showClipping: $editor.showClipping)
                Divider()
            }
            group(.crop, "crop") { framingControls }
            group(.light, "sun.max", expanded: true) {
                adjust("Exposure", \.exposure, -3...3, step: 0.1, unit: " EV")
                adjust("Contrast", \.contrast)
                adjust("Highlights", \.highlights)
                adjust("Shadows", \.shadows)
                adjust("Whites", \.whites)
                adjust("Blacks", \.blacks)
            }
            group(.color, "paintpalette") {
                adjust("Temperature", \.temperature)
                adjust("Tint", \.tint)
                adjust("Saturation", \.saturation)
                adjust("Vibrance", \.vibrance)
                Divider()
                adjust("Shadow Warmth", \.shadowTone)
                adjust("Highlight Warmth", \.highlightTone)
            }
            group(.curve, "chart.xyaxis.line") {
                StudioCurve(editor: editor, selected: $session.curveInput)
            }
            group(.detail, "viewfinder") {
                adjust("Sharpness", \.sharpen, 0...100)
                adjust("Texture", \.texture)
                adjust("Clarity", \.clarity)
                adjust("Noise Reduction", \.noiseReduction, 0...100)
            }
            group(.optics, "camera.aperture") {
                adjust("Vignette", \.vignette, 0...100)
                adjust("Edge Softness", \.edgeSoftness, 0...100)
                adjust("Chromatic Aberration", \.aberration, 0...100)
            }
            group(.film, "film") {
                adjust("Grain", \.grain, 0...100)
                adjust("Grain Size", \.grainSize, 0...100)
                adjust("Grain Structure", \.grainStructure, 0...100)
                Divider()
                adjust("Bloom", \.bloom, 0...100)
                adjust("Halation", \.halation, 0...100)
                adjust("Haze", \.glare, 0...100)
                adjust("Light Leak", \.leak, 0...100)
            }
            group(.flash, "bolt") {
                StudioSlider(
                    label: "Direct Flash", value: $editor.adjustments.development.flashIntensity,
                    range: 0...100, reset: editor.adjustments.development.cameraFlash, editor: editor)
                adjust("Apparent Distance", \.flashDistance, 0...100)
                adjust("Light Falloff", \.flashFalloff, 0...100)
                Text("Set flash to 0% to turn it off. Double-click its value to restore the camera default.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func group<Content: View>(
        _ section: AdjustmentGroup, _ symbol: String, expanded: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        let modified = section.resetting(editor.adjustments) != editor.adjustments
        InspectorDisclosure(
            title: section.rawValue, symbol: symbol,
            isExpanded: Binding(
                get: { session.adjustmentGroups[symbol] ?? expanded },
                set: { session.adjustmentGroups[symbol] = $0 }),
            reset: modified ? { editor.adjustments = section.resetting(editor.adjustments) } : nil
        ) { content() }
    }

    private func adjust(
        _ title: String, _ path: WritableKeyPath<Development, Double>,
        _ range: ClosedRange<Double> = -100...100, step: Double = 1, unit: String = "%"
    ) -> some View {
        StudioSlider(
            label: title, value: $editor.adjustments.development[dynamicMember: path],
            range: range, reset: Development()[keyPath: path], step: step, unit: unit, editor: editor)
    }

    @ViewBuilder private var framingControls: some View {
        let framing = editor.adjustments.framing
        HStack {
            Text("Aspect Ratio")
            Spacer(minLength: 4)
            Picker("Aspect Ratio", selection: $editor.adjustments.framing.ratio) {
                ForEach(CropRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden()
            Button("Rotate Left", systemImage: "rotate.left") {
                editor.adjustments.framing.turns = (framing.turns + 3) % 4
            }.help("Rotate 90° counterclockwise")
            Button("Rotate Right", systemImage: "rotate.right") {
                editor.adjustments.framing.turns = (framing.turns + 1) % 4
            }.help("Rotate 90° clockwise")
        }.labelStyle(.iconOnly)
        StudioSlider(
            label: "Straighten", value: $editor.adjustments.framing.straighten,
            range: -15...15, reset: 0, step: 0.1, unit: "°", editor: editor)
        if framing.ratio == .free {
            StudioSlider(
                label: "Width", value: $editor.adjustments.framing.width,
                range: 10...100, reset: 100, editor: editor)
            StudioSlider(
                label: "Height", value: $editor.adjustments.framing.height,
                range: 10...100, reset: 100, editor: editor)
        } else {
            StudioSlider(
                label: "Crop Zoom", value: $editor.adjustments.framing.zoom,
                range: 100...300, reset: 100, editor: editor)
        }
        if let source = editor.engine?.size {
            let full = Framing(turns: framing.turns, straighten: framing.straighten).size(for: source)
            let cropped = framing.size(for: source)
            if cropped.width < full.width {
                StudioSlider(
                    label: "Horizontal Position", value: $editor.adjustments.framing.x,
                    range: -100...100, reset: 0, editor: editor)
            }
            if cropped.height < full.height {
                StudioSlider(
                    label: "Vertical Position", value: $editor.adjustments.framing.y,
                    range: -100...100, reset: 0, editor: editor)
            }
        }
    }
}

private struct StudioCurve: View {
    @ObservedObject var editor: Editor
    @Binding var selected: Int
    @GestureState private var dragging = false

    private var levels: [Double] {
        let curve = editor.adjustments.development.curve
        return curve.count == 5 ? curve : Development().curve
    }

    private func set(_ value: Double, at index: Int) {
        var next = levels
        next[index] = max(0, min(100, value.rounded()))
        editor.adjustments.development.curve = next
    }

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { geo in
                let size = geo.size
                let points = levels.enumerated().map { index, level in
                    CGPoint(x: size.width * Double(index) / 4, y: size.height * (1 - level / 100))
                }
                Canvas { context, rect in
                    var grid = Path()
                    for i in 0...4 {
                        let x = rect.width * Double(i) / 4
                        let y = rect.height * Double(i) / 4
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: rect.height))
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: rect.width, y: y))
                    }
                    grid.move(to: CGPoint(x: 0, y: rect.height))
                    grid.addLine(to: CGPoint(x: rect.width, y: 0))
                    context.stroke(grid, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
                    let neutral = Double(selected) / 4
                    var tick = Path()
                    tick.move(to: CGPoint(x: rect.width * neutral - 5, y: rect.height * (1 - neutral)))
                    tick.addLine(to: CGPoint(x: rect.width * neutral + 5, y: rect.height * (1 - neutral)))
                    context.stroke(tick, with: .color(.secondary), lineWidth: 2)
                    var response = Path()
                    response.addLines(points)
                    context.stroke(response, with: .color(.focaleAccent), lineWidth: 2)
                    for (i, p) in points.enumerated() {
                        let dot = Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
                        context.fill(
                            dot, with: .color(i == selected ? .focaleAccent : Color(nsColor: .windowBackgroundColor)))
                        context.stroke(dot, with: .color(.focaleAccent), lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle().inset(by: -6))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($dragging) { _, flag, _ in flag = true }
                        .onChanged { event in
                            guard size.width > 0, size.height > 0 else { return }
                            editor.beginGesture()
                            selected = max(0, min(4, Int((event.startLocation.x * 4 / size.width).rounded())))
                            set(100 * (1 - event.location.y / size.height), at: selected)
                        }.onEnded { _ in editor.endGesture() }
                )
                .onChange(of: dragging) { _, value in if !value { editor.endGesture() } }
            }.frame(height: 124).padding(7)
            InspectorSegments(
                title: "Input Level", selection: $selected, options: (0...4).map { ($0, String($0 * 25)) })
            StudioSlider(
                label: "Output at \(selected * 25)",
                value: Binding(
                    get: { levels[selected] }, set: { set($0, at: selected) }
                ), range: 0...100, reset: Double(selected * 25), editor: editor)
        }
    }
}

private struct StudioHistogram: View {
    let image: CGImage
    @Binding var showClipping: Bool
    @State private var bins: [Double] = []

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Histogram").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Toggle("Clipping", isOn: $showClipping)
                    .toggleStyle(.switch).controlSize(.small)
                    .help("Show clipped shadows in blue and blown highlights in red")
            }
            Canvas { context, rect in
                guard !bins.isEmpty else { return }
                let width = rect.width / CGFloat(bins.count)
                var path = Path()
                path.move(to: CGPoint(x: 0, y: rect.height))
                for (i, level) in bins.enumerated() {
                    let x = width * CGFloat(i)
                    let y = rect.height * (1 - level)
                    path.addLine(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x + width, y: y))
                }
                path.addLine(to: CGPoint(x: rect.width, y: rect.height))
                path.closeSubpath()
                context.fill(path, with: .color(.primary.opacity(0.55)))
            }
            .frame(height: 64)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .accessibilityLabel("Preview luminance distribution")
            if showClipping {
                HStack {
                    Label {
                        Text("Shadows")
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(.blue)
                    }
                    Spacer()
                    Label {
                        Text("Highlights")
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(.red)
                    }
                }.font(.callout)
            }
        }
        .task(id: ObjectIdentifier(image)) {
            let result = await Self.measure(image)
            if !Task.isCancelled { bins = result }
        }
    }

    // Sample sRGB off the main thread, skipping transparent pixels.
    nonisolated private static func measure(_ image: CGImage) async -> [Double] {
        let w = min(256, image.width)
        let h = min(256, image.height)
        let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard !Task.isCancelled, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let bitmap = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space, bitmapInfo: flags), let base = bitmap.data?.assumingMemoryBound(to: UInt8.self)
        else { return [] }
        bitmap.interpolationQuality = .none
        bitmap.setBlendMode(.copy)
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var counts = [Double](repeating: 0, count: 128)
        for i in stride(from: 0, to: w * h * 4, by: 4) {
            let alpha = Double(base[i + 3])
            if alpha == 0 { continue }
            let luma = 0.2126 * Double(base[i]) + 0.7152 * Double(base[i + 1]) + 0.0722 * Double(base[i + 2])
            counts[min(127, Int((255 * luma / alpha).rounded()) / 2)] += alpha
        }
        let maxCount = max(1, counts.max() ?? 1)
        return counts.map { sqrt($0 / maxCount) }
    }
}
