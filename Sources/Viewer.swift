import SwiftUI

struct Viewer: View {
    @ObservedObject var editor: Editor
    let engine: PortraitEngine
    let photo: CGImage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var focused: Bool
    @GestureState private var dragging = false
    @State private var ignoreDrag = false
    @State private var cursor: CGPoint?
    @State private var marker: CGPoint?
    @State private var imageFrame = CGRect.zero
    @State private var panOrigin: CGPoint?
    @State private var pinch: (zoom: Double, point: CGPoint, location: CGPoint)?

    private var layout: Framing.Layout { editor.adjustments.framing.layout(for: engine.size) }
    private var visiblePhoto: CGImage {
        if original { return editor.referenceImage ?? engine.original }
        if editor.showClipping && editor.mode != .mask, let warning = editor.clippingImage { return warning }
        return photo
    }

    private var original: Bool { editor.mode == .original || editor.peeking }
    private var split: Bool { editor.mode == .split && !original }
    private var comparisonSource: CGImage? {
        editor.comparison == .original ? (editor.referenceImage ?? engine.original) : editor.comparisonImage
    }
    private var radial: Bool {
        !original && !split && editor.adjustments.radial && !editor.painting && canFocus
    }

    private var canFocus: Bool {
        editor.adjustments.needsFocus || editor.mode == .mask
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ScrollViewReader { reader in
                    canvas(geo.size, reader: reader)
                }
            }.padding([.top, .horizontal], 16)
            infoBar
        }
        .background(Color(white: contrast == .increased ? 0 : 0.085))
        .environment(\.colorScheme, .dark)
        .overlay(alignment: .bottom) {
            if let hint = editor.focusHint, !original && !split {
                Text(hint).font(.callout).multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 28).padding(.bottom, 56).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            if let url = editor.saved {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Photo Exported")
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                        editor.saved = nil
                    }
                    Button {
                        editor.saved = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain).accessibilityLabel("Close")
                }
                .padding(12).background(.regularMaterial, in: Capsule())
                .padding(.top, 24)
                .task(id: url) {
                    try? await Task.sleep(for: .seconds(6))
                    if !Task.isCancelled { editor.saved = nil }
                }
            }
        }
        .sheet(isPresented: $editor.inspecting) {
            DetailLoupe(engine: engine, settings: editor.adjustments, options: editor.options, preview: photo)
        }
        .onChange(of: editor.file, initial: true) { _, _ in
            marker = nil
            focused = true
        }
        .onChange(of: editor.mode) { _, _ in
            if dragging { ignoreDrag = true }
            editor.peeking = false
            marker = nil
            focused = true
        }
        .onChange(of: focused) { _, active in if !active { editor.peeking = false } }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            editor.peeking = false
        }
        .task(id: marker) {
            guard marker != nil else { return }
            try? await Task.sleep(for: .milliseconds(850))
            if !Task.isCancelled {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { marker = nil }
            }
        }
    }

    private var infoBar: some View {
        HStack(spacing: 10) {
            if let index = editor.batch.firstIndex(where: { $0 == editor.file }) {
                Label("\(index + 1) / \(editor.batch.count)", systemImage: "square.stack").fixedSize()
            }
            if original {
                Text("Original").fontWeight(.medium)
            } else if split {
                Picker("Left Image", selection: $editor.comparison) {
                    ForEach(Comparison.allCases, id: \.self) { comparison in
                        if (comparison != .uniform || editor.adjustments.portraitEnabled)
                            && (comparison != .noPrint || editor.adjustments.development.printing != nil)
                        {
                            Text(comparison.rawValue).tag(comparison)
                        }
                    }
                }
                .labelsHidden().pickerStyle(.menu).buttonStyle(.bordered).controlSize(.small).frame(width: 136)
                .help("Choose a reference for the left side of the divider")
                if editor.comparison != .original && editor.comparisonImage == nil {
                    ProgressView().controlSize(.small).accessibilityLabel("Preparing comparison")
                }
            } else if editor.mode == .mask {
                if editor.showBlur {
                    HStack(spacing: 8) {
                        Text("Sharp")
                        Capsule().fill(
                            LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing)
                        )
                        .overlay { Capsule().stroke(.white.opacity(0.55), lineWidth: 1) }
                        .frame(width: 100, height: 9)
                        Text("Max Blur")
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Black marks sharp areas and white marks maximum blur")
                } else {
                    Circle().fill(.blue).frame(width: 8)
                    Text("In Focus")
                }
            } else {
                if editor.depthLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(
                        systemName: editor.depthAvailable && editor.adjustments.depthEnabled
                            ? "square.3.layers.3d" : "circle.dotted"
                    ).foregroundStyle(.secondary)
                }
                Text(editor.depthStatus).lineLimit(1).help(editor.depthStatus)
            }
            Spacer(minLength: 4)
            ViewThatFits(in: .horizontal) {
                Text("\(Int(layout.size.width)) × \(Int(layout.size.height))")
                    .monospacedDigit().foregroundStyle(.secondary).fixedSize()
                Color.clear.frame(width: 0, height: 0)
            }.layoutPriority(-1)
            Button {
                editor.zoom = max(1, editor.zoom - 0.5)
            } label: {
                Image(systemName: "minus.magnifyingglass")
            }.disabled(editor.zoom <= 1).accessibilityLabel("Zoom Out").keyboardShortcut("-")
            Button {
                editor.zoom = 1
            } label: {
                Text(editor.zoom == 1 ? "Fit" : String(format: "× %.1f", editor.zoom))
                    .monospacedDigit().frame(width: 48)
            }.help("Fit photo to window (⌘0)").keyboardShortcut("0")
            Button {
                editor.zoom = min(5, editor.zoom + 0.5)
            } label: {
                Image(systemName: "plus.magnifyingglass")
            }.disabled(editor.zoom >= 5).accessibilityLabel("Zoom In").keyboardShortcut("+")
        }
        .buttonStyle(.plain)
        .font(.callout).padding(.horizontal, 18).frame(height: 42)
    }

    private func canvas(_ viewport: CGSize, reader: ScrollViewProxy) -> some View {
        let scale = min(viewport.width / layout.size.width, viewport.height / layout.size.height) * editor.zoom
        let size = CGSize(width: layout.size.width * scale, height: layout.size.height * scale)
        return ScrollView([.horizontal, .vertical]) {
            picture(size, viewport: viewport, reader: reader)
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("viewport"))
                } action: {
                    imageFrame = $0
                }
                .id("photo")
                .frame(minWidth: viewport.width, minHeight: viewport.height)
        }
        .coordinateSpace(name: "viewport")
        .defaultScrollAnchor(.center)
        .scrollIndicators(.hidden)
        .simultaneousGesture(
            MagnifyGesture().onChanged { gesture in
                if pinch == nil {
                    pinch = (editor.zoom, normalized(gesture.startLocation), gesture.startLocation)
                }
                if let pinch { editor.zoom = min(5, max(1, pinch.zoom * gesture.magnification)) }
            }.onEnded { _ in pinch = nil }
        )
        .onChange(of: size) { _, newSize in
            guard editor.zoom > 1 else { return }
            let center = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
            let target = editor.adjustments.radial ? editor.adjustments.center : editor.adjustments.focusPoint
            let point = pinch?.point ?? target.map(layout.displayPoint) ?? normalized(center)
            let location = pinch?.location ?? center
            let offset = CGPoint(x: newSize.width * point.x - location.x, y: newSize.height * point.y - location.y)
            scroll(reader, size: newSize, viewport: viewport, offset: offset)
        }
        .focusable().focused($focused)
        .onKeyPress(.space, phases: [.down, .repeat, .up]) { press in
            if press.phase == .up {
                editor.peeking = false
                return .handled
            }
            guard editor.mode != .original && !dragging else { return .ignored }
            if press.phase == .down { editor.peeking = true }
            return .handled
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            guard split || radial else { return .ignored }
            switch press.key {
            case .leftArrow: move(dx: -0.025, dy: 0)
            case .rightArrow: move(dx: 0.025, dy: 0)
            case .upArrow where !split: move(dx: 0, dy: -0.025)
            case .downArrow where !split: move(dx: 0, dy: 0.025)
            default: return .ignored
            }
            return .handled
        }
    }

    private func normalized(_ location: CGPoint) -> CGPoint {
        CGPoint(
            x: min(1, max(0, (location.x - imageFrame.minX) / max(1, imageFrame.width))),
            y: min(1, max(0, (location.y - imageFrame.minY) / max(1, imageFrame.height))))
    }

    private func scroll(_ reader: ScrollViewProxy, size: CGSize, viewport: CGSize, offset: CGPoint) {
        // scrollTo aligns the same relative point in the photo and the viewport.
        let x = offset.x / max(1, size.width - viewport.width)
        let y = offset.y / max(1, size.height - viewport.height)
        reader.scrollTo("photo", anchor: UnitPoint(x: min(1, max(0, x)), y: min(1, max(0, y))))
    }

    private func picture(_ size: CGSize, viewport: CGSize, reader: ScrollViewProxy) -> some View {
        let frame = ZStack {
            if split, let source = comparisonSource {
                comparison(source, size: size, viewport: viewport)
            } else {
                Image(decorative: visiblePhoto, scale: 1).resizable()
            }
            if !split && !original {
                if editor.painting, let cursor {
                    let diameter =
                        editor.brushSize / 100 * min(engine.size.width, engine.size.height) * size.width
                        / layout.size.width
                    Circle().stroke(.black.opacity(0.65), lineWidth: 3)
                        .overlay { Circle().stroke(.white, lineWidth: 1) }
                        .frame(width: diameter, height: diameter).position(cursor).allowsHitTesting(false)
                } else if let point = radial && (dragging || editor.mode == .mask) ? editor.adjustments.center : marker
                {
                    let display = layout.displayPoint(point)
                    Image(systemName: "viewfinder").font(.system(size: 32, weight: .medium))
                        .foregroundStyle(.yellow).shadow(color: .black, radius: 2)
                        .position(x: size.width * display.x, y: size.height * display.y)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: size.width, height: size.height).clipped()
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let point): if editor.painting { cursor = point }
            case .ended: cursor = nil
            }
        }
        .onChange(of: editor.painting) { _, _ in cursor = nil }
        .onChange(of: dragging) { _, active in
            if !active {
                panOrigin = nil
                ignoreDrag = false
                editor.endGesture()
            }
        }
        .gesture(photoGesture(size, viewport: viewport, reader: reader))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Photo, " + (original ? "Original" : editor.mode.rawValue))
        .accessibilityHint("Hold the Space bar to see the original.")
        .help(editor.file?.lastPathComponent ?? "")
        return Group {
            if editor.mode == .split || radial {
                frame.accessibilityValue(
                    (split ? editor.split : editor.adjustments.center.x)
                        .formatted(.percent.precision(.fractionLength(0)))
                )
                .accessibilityAdjustableAction { direction in
                    move(dx: direction == .increment ? 0.05 : -0.05, dy: 0)
                }
            } else {
                frame
            }
        }
    }

    private func comparison(_ source: CGImage, size: CGSize, viewport: CGSize) -> some View {
        ZStack {
            let width = min(size.width, viewport.width)
            let height = min(size.height, viewport.height)
            let left = max(0, -imageFrame.minX)
            let top = max(0, -imageFrame.minY)
            let x = min(size.width, left + width * editor.split)
            // Clip both images so translucent PNGs retain their original opacity.
            Image(decorative: source, scale: 1).resizable()
                .mask(alignment: .leading) { Rectangle().frame(width: x) }
            Image(decorative: visiblePhoto, scale: 1).resizable()
                .mask(alignment: .trailing) { Rectangle().frame(width: size.width - x) }
            Rectangle().fill(.white).frame(width: 2).position(x: x, y: size.height / 2)
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.black)
                .frame(width: 34, height: 34).background(.white, in: Circle())
                .shadow(radius: 3).position(x: x, y: top + height / 2)
            HStack {
                Text(editor.comparison.rawValue).padding(7).background(
                    .black.opacity(0.65), in: Capsule())
                Spacer()
                Text("Edited").padding(7).background(.black.opacity(0.65), in: Capsule())
            }.font(.caption.bold()).padding(10).frame(width: width)
                .position(x: left + width / 2, y: top + 24)
        }
    }

    private func photoGesture(_ size: CGSize, viewport: CGSize, reader: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("viewport"))
            .updating($dragging) { _, flag, _ in flag = true }
            .onChanged { drag in
                focused = true
                if editor.peeking { ignoreDrag = true }
                guard !ignoreDrag else { return }
                let point = layout.sourcePoint(normalized(drag.location))
                if split {
                    let fraction = (drag.location.x - max(0, imageFrame.minX)) / max(1, min(size.width, viewport.width))
                    editor.split = min(0.975, max(0.025, fraction))
                } else if !original && editor.painting {
                    editor.paint(at: point, inverted: NSEvent.modifierFlags.contains(.option))
                } else if radial {
                    editor.beginGesture()
                    editor.focus(point)
                } else if editor.zoom > 1
                    && (panOrigin != nil || hypot(drag.translation.width, drag.translation.height) >= 5)
                {
                    if panOrigin == nil { panOrigin = imageFrame.origin }
                    guard let panOrigin else { return }
                    let offset = CGPoint(
                        x: -panOrigin.x - drag.translation.width, y: -panOrigin.y - drag.translation.height)
                    scroll(reader, size: size, viewport: viewport, offset: offset)
                }
            }
            .onEnded { drag in
                defer { editor.endGesture() }
                guard canFocus && !ignoreDrag && !original && !split && !editor.painting && panOrigin == nil else {
                    return
                }
                if !radial && hypot(drag.translation.width, drag.translation.height) >= 5 { return }
                let point = layout.sourcePoint(normalized(drag.location))
                marker = point
                if !radial { editor.focus(point) }
            }
    }

    private func move(dx: Double, dy: Double) {
        if split {
            editor.split = min(1, max(0, editor.split + dx))
        } else if radial {
            let point = layout.displayPoint(editor.adjustments.center)
            let moved = CGPoint(x: min(1, max(0, point.x + dx)), y: min(1, max(0, point.y + dy)))
            editor.focus(layout.sourcePoint(moved))
        }
    }
}
