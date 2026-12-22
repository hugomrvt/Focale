import Accessibility
import SwiftUI

func photoPosition(_ point: CGPoint) -> String {
    let style = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0...1))
    return "X \(Double(point.x).formatted(style)), Y \(Double(point.y).formatted(style))"
}

private func cueAnimation(_ duration: Double, reduced: Bool) -> Animation {
    .timingCurve(0.23, 1, 0.32, 1, duration: reduced ? 0.09 : duration)
}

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
    @State private var marker: FocusMarker?
    @State private var optionDown = false
    @State private var modifierMonitor: Any?
    @State private var depthCheck = false
    @State private var imageFrame = CGRect.zero
    @State private var panOrigin: CGPoint?
    @State private var pinch: (zoom: Double, point: CGPoint, location: CGPoint)?
    @State private var savedCenters: [Surface: CGPoint] = [:]

    private enum Surface { case photo, mask, export }
    private struct CanvasLayout: Equatable {
        let surface: Surface
        let viewport: CGSize
        let size: CGSize
    }

    private var layout: Framing.Layout { editor.adjustments.framing.layout(for: engine.size) }
    private var visiblePhoto: CGImage {
        if original { return editor.referenceImage ?? engine.original }
        if !editor.showingExport && editor.showClipping && editor.mode != .mask, let warning = editor.clippingImage {
            return warning
        }
        return photo
    }

    private var original: Bool { !editor.showingExport && (editor.mode == .original || editor.peeking) }
    private var split: Bool { !editor.showingExport && editor.mode == .split && !original && !editor.isPreparingMask }
    private var comparisonSource: CGImage? {
        editor.comparison == .original ? (editor.referenceImage ?? engine.original) : editor.comparisonImage
    }
    private var radial: Bool {
        !original && !split && editor.adjustments.radial && !editor.painting && canFocus
    }

    private var canFocus: Bool {
        !editor.showingExport && !editor.isPreparingMask && (editor.adjustments.needsFocus || editor.mode == .mask)
    }

    private var brushLabel: String {
        let sharp = dragging ? editor.adjustments.strokes.last?.sharp : nil
        return (sharp ?? ((editor.tool == .sharp) != optionDown)) ? "Sharp" : "Blur"
    }

    private var canvasHint: String {
        if editor.showingExport || original || editor.isPreparingMask { return "" }
        if split {
            return "\(editor.comparison.rawValue) left, Edited right. Use left and right arrows to move the divider."
        }
        if radial { return "Use the arrow keys to move radial focus." }
        if editor.painting { return "Drag to paint \(brushLabel). Hold Option to switch brushes." }
        return "Hold the Space bar to see the original."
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
            if let point = editor.focusHint, canFocus, !original, !split, !editor.painting, !radial {
                HStack(spacing: 12) {
                    Text("No subject here")
                    Button("Use Radial Focus Here") {
                        editor.useRadialFocusHere()
                        marker = FocusMarker(point: point, phase: .radial)
                        focused = true
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Use radial focus at the last click (⌘Return)")
                    Button(action: editor.dismissFocusHint) {
                        Image(systemName: "xmark.circle.fill").frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss focus suggestion").keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .padding(.horizontal, 16)
                .padding(.bottom, editor.waitingForExport || editor.exportStopped ? 98 : 56)
            }
        }
        .overlay(alignment: .top) {
            ZStack {
                if let url = editor.saved {
                    ExportReceipt(url: url, withoutDepth: editor.savedWithoutDepth) {
                        if editor.saved == url { editor.saved = nil }
                    }
                    .id(url)
                    .transition(ReceiptTransition(reduced: reduceMotion))
                }
            }
            .padding(.top, 24).padding(.horizontal, 16)
            .animation(cueAnimation(editor.saved == nil ? 0.12 : 0.16, reduced: reduceMotion), value: editor.saved)
        }
        .sheet(isPresented: $editor.inspecting) {
            DetailLoupe(engine: engine, settings: editor.adjustments, options: editor.options, preview: photo)
        }
        .onChange(of: ObjectIdentifier(engine), initial: true) { _, _ in
            marker = nil
            savedCenters = [:]
            depthCheck = editor.depthAvailable && !editor.depthLoading
            focused = true
        }
        .onChange(of: editor.depthAvailable && !editor.depthLoading) { _, ready in
            if !ready {
                depthCheck = false
            } else {
                withAnimation(cueAnimation(0.12, reduced: reduceMotion)) { depthCheck = true }
                if editor.adjustments.needsExportDepth {
                    AccessibilityNotification.Announcement(editor.depthStatus).post()
                }
            }
        }
        .onChange(of: editor.showingExport ? nil : editor.mode) { _, _ in
            if dragging { ignoreDrag = true }
            editor.peeking = false
            cursor = nil
            marker = nil
            // Keep the window's Escape route active unless the size field needs correction.
            focused = !editor.showingExport || (try? editor.options.target(for: editor.displayedSize)) != nil
        }
        .onChange(of: editor.adjustments.radial) { _, enabled in
            if enabled && editor.focusHint != nil { editor.dismissFocusHint() }
            if !enabled || marker?.phase != .radial { marker = nil }
        }
        .onChange(of: editor.peeking) { _, active in if active { marker = nil } }
        .onChange(of: editor.tool) { _, _ in
            cursor = nil
            marker = nil
            if dragging { ignoreDrag = true }
        }
        .onChange(of: dragging) { _, active in
            if !active {
                panOrigin = nil
                ignoreDrag = false
                editor.endGesture()
            }
        }
        .onChange(of: focused) { _, active in if !active { editor.peeking = false } }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            editor.peeking = false
        }
        .onAppear {
            let pressed = $optionDown
            modifierMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                pressed.wrappedValue = event.modifierFlags.contains(.option)
                return event
            }
        }
        .onDisappear {
            if let modifierMonitor { NSEvent.removeMonitor(modifierMonitor) }
            modifierMonitor = nil
        }
    }

    private var infoBar: some View {
        HStack(spacing: 6) {
            if editor.isPreparingMask && !original {
                Label(editor.mode == .mask ? "Preparing mask…" : "Preparing photo…", systemImage: "circle.dotted")
                    .lineLimit(1)
            } else if marker?.phase == .selecting {
                Label("Selecting subject…", systemImage: "viewfinder").lineLimit(1)
            } else if original {
                Text("Original").fontWeight(.medium)
            } else if split {
                Text("Left").accessibilityHidden(true)
                Picker("Left Image", selection: $editor.comparison) {
                    ForEach(Comparison.allCases, id: \.self) { comparison in
                        if (comparison != .uniform || editor.adjustments.portraitEnabled)
                            && (comparison != .noFilter || editor.adjustments.development.filter != nil)
                            && (comparison != .noPrint || editor.adjustments.development.printing != nil)
                        {
                            Text(comparison.rawValue).tag(comparison)
                        }
                    }
                }
                .labelsHidden().pickerStyle(.menu).buttonStyle(.bordered).frame(width: 168)
                .help("Choose a reference for the left side of the divider")
                if editor.comparison != .original && editor.comparisonImage == nil {
                    ProgressView().controlSize(.small).accessibilityLabel("Preparing comparison")
                }
            } else if editor.mode == .mask {
                if editor.showBlur {
                    HStack(spacing: 8) {
                        Text("Sharp").fixedSize()
                        Capsule().fill(
                            LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing)
                        )
                        .overlay { Capsule().stroke(.white.opacity(0.55), lineWidth: 1) }
                        .frame(minWidth: 32, idealWidth: 100, maxWidth: 100).frame(height: 9)
                        Text("Max Blur").fixedSize()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Black marks sharp areas and white marks maximum blur")
                } else {
                    Circle().fill(.blue).frame(width: 8)
                    Text("In Focus")
                }
            } else {
                ZStack {
                    if editor.depthLoading && editor.adjustments.needsExportDepth {
                        ProgressView().controlSize(.small)
                    } else if editor.depthAvailable && editor.adjustments.needsExportDepth {
                        Image(systemName: "checkmark.circle.fill")
                            .opacity(depthCheck ? 1 : (reduceMotion ? 0.75 : 0))
                    } else {
                        Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                    }
                }
                .frame(width: 16, height: 16).accessibilityHidden(true)
                Text(editor.depthStatus).lineLimit(1).help(editor.depthStatus)
            }
            Spacer(minLength: 4)
            if !editor.isPreparingMask {
                if editor.painting && !original {
                    toolLabel(brushLabel, icon: "paintbrush")
                } else if radial {
                    toolLabel("Radial", icon: "scope")
                } else if !split && editor.zoom > 1 {
                    toolLabel("Pan", icon: "hand.raised")
                }
            }
            let size = layout.size
            let source = size == engine.size ? "Source" : "Crop"
            ViewThatFits(in: .horizontal) {
                Text("\(source) \(Int(size.width)) × \(Int(size.height)) px")
                    .monospacedDigit().foregroundStyle(.secondary).fixedSize()
                    .help("Photo dimensions before resizing in Export")
                Color.clear.frame(width: 0, height: 0)
            }.layoutPriority(-2)
            Button {
                editor.zoom = max(1, editor.zoom - 0.5)
            } label: {
                Image(systemName: "minus.magnifyingglass").frame(width: 28, height: 28).contentShape(Rectangle())
            }.disabled(editor.zoom <= 1).accessibilityLabel("Zoom Out").help("Zoom out (⌘−)").keyboardShortcut("-")
            Button {
                editor.zoom = 1
            } label: {
                Text(editor.zoom == 1 ? "Fit" : String(format: "× %.1f", editor.zoom))
                    .monospacedDigit().frame(width: 48, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel("Fit Photo to Window")
            .accessibilityValue(editor.zoom == 1 ? "Fit" : String(format: "%.1f times fit", editor.zoom))
            .help("Fit photo to window (⌘0)").keyboardShortcut("0")
            Button {
                editor.zoom = min(5, editor.zoom + 0.5)
            } label: {
                Image(systemName: "plus.magnifyingglass").frame(width: 28, height: 28).contentShape(Rectangle())
            }.disabled(editor.zoom >= 5).accessibilityLabel("Zoom In").help("Zoom in (⌘+)").keyboardShortcut("+")
        }
        .buttonStyle(.borderless)
        .font(.callout).padding(.horizontal, 18).frame(height: 42)
    }

    private func toolLabel(_ title: String, icon: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Label(title, systemImage: icon).fixedSize()
            Image(systemName: icon)
        }
        .accessibilityLabel(title).help(title).layoutPriority(-1)
    }

    private func canvas(_ viewport: CGSize, reader: ScrollViewProxy) -> some View {
        let scale = min(viewport.width / layout.size.width, viewport.height / layout.size.height) * editor.zoom
        let size = CGSize(width: layout.size.width * scale, height: layout.size.height * scale)
        let surface: Surface = editor.showingExport ? .export : (editor.mode == .mask ? .mask : .photo)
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
        .onChange(of: CanvasLayout(surface: surface, viewport: viewport, size: size)) { previous, _ in
            // Opening an inspector can resize the canvas. Keep the same detail under the center.
            let current = normalized(CGPoint(x: previous.viewport.width / 2, y: previous.viewport.height / 2))
            let point: CGPoint
            if previous.surface != surface {
                if savedCenters[surface] == nil { savedCenters[previous.surface] = current }
                point = savedCenters.removeValue(forKey: surface) ?? current
            } else if previous.viewport != viewport {
                point = current
            } else {
                let target = editor.adjustments.radial ? editor.adjustments.center : editor.adjustments.focusPoint
                point = pinch?.point ?? target.map(layout.displayPoint) ?? current
            }
            guard editor.zoom > 1 else { return }
            let center = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
            let location = pinch?.location ?? center
            let offset = CGPoint(x: size.width * point.x - location.x, y: size.height * point.y - location.y)
            scroll(reader, size: size, viewport: viewport, offset: offset)
        }
        .focusable().focused($focused)
        .onKeyPress(.space, phases: [.down, .repeat, .up]) { press in
            guard !editor.showingExport else { return .ignored }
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
            if editor.showingExport && editor.isPreparingMask {
                // The last rendered frame still contains the mask while Export is opening.
                ProgressView()
            } else if split, let source = comparisonSource {
                comparison(source, size: size, viewport: viewport)
            } else {
                Image(decorative: visiblePhoto, scale: 1).resizable()
            }
            if !split && !original && !editor.isPreparingMask && !editor.showingExport {
                if editor.painting, let cursor {
                    let diameter =
                        editor.brushSize / 100 * min(engine.size.width, engine.size.height) * size.width
                        / layout.size.width
                    Circle().stroke(.black.opacity(0.65), lineWidth: 3)
                        .overlay { Circle().stroke(.white, lineWidth: 1) }
                        .frame(width: diameter, height: diameter).position(cursor).allowsHitTesting(false)
                    brushBadge(at: cursor, radius: diameter / 2, size: size, viewport: viewport)
                } else if radial && (dragging || editor.mode == .mask) {
                    let display = layout.displayPoint(editor.adjustments.center)
                    focusBrackets.position(x: size.width * display.x, y: size.height * display.y)
                } else if let marker {
                    let display = layout.displayPoint(marker.point)
                    focusBrackets
                        .modifier(
                            FocusFeedback(marker: marker) {
                                if self.marker?.id == marker.id { self.marker = nil }
                            }
                        )
                        .id(marker.id)
                        .position(x: size.width * display.x, y: size.height * display.y)
                }
            }
        }
        .frame(width: size.width, height: size.height).clipped()
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                if editor.painting {
                    cursor = point
                    optionDown = NSEvent.modifierFlags.contains(.option)
                }
            case .ended: cursor = nil
            }
        }
        .gesture(photoGesture(size, viewport: viewport, reader: reader))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            editor.showingExport ? "Export preview" : "Photo, " + (original ? "Original" : editor.mode.rawValue)
        )
        .accessibilityHint(canvasHint)
        .help(editor.file?.lastPathComponent ?? "")
        return Group {
            if split {
                frame.accessibilityValue(editor.split.formatted(.percent.precision(.fractionLength(0...2))))
                    .accessibilityAdjustableAction { direction in
                        move(dx: direction == .increment ? 0.05 : -0.05, dy: 0)
                    }
            } else if radial {
                frame.accessibilityValue(photoPosition(layout.displayPoint(editor.adjustments.center)))
                    .accessibilityAdjustableAction { direction in
                        move(dx: direction == .increment ? 0.05 : -0.05, dy: 0)
                    }
                    .accessibilityAction(named: "Move up") { move(dx: 0, dy: -0.05, announce: true) }
                    .accessibilityAction(named: "Move down") { move(dx: 0, dy: 0.05, announce: true) }
            } else {
                frame
            }
        }
    }

    private var focusBrackets: some View {
        Image(systemName: "viewfinder").font(.system(size: 32, weight: .medium))
            .foregroundStyle(.yellow).shadow(color: .black, radius: 2)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func brushBadge(at point: CGPoint, radius: CGFloat, size: CGSize, viewport: CGSize) -> some View {
        let visible = CGRect(origin: .zero, size: size).intersection(
            CGRect(x: -imageFrame.minX, y: -imageFrame.minY, width: viewport.width, height: viewport.height))
        let x = min(visible.maxX - 25, max(visible.minX + 25, point.x))
        let y = min(visible.maxY - 10, max(visible.minY + 10, point.y))
        let candidates = [
            CGPoint(x: x, y: point.y + radius + 16), CGPoint(x: x, y: point.y - radius - 16),
            CGPoint(x: point.x + radius + 31, y: y), CGPoint(x: point.x - radius - 31, y: y),
        ]
        if visible.width >= 48, visible.height >= 18,
            let position = candidates.first(where: { visible.insetBy(dx: 24, dy: 9).contains($0) })
        {
            Text(brushLabel).font(.caption.bold()).foregroundStyle(.white)
                .frame(width: 48, height: 18).background(.black.opacity(0.8), in: Capsule())
                .position(position).allowsHitTesting(false)
        }
    }

    private func comparison(_ source: CGImage, size: CGSize, viewport: CGSize) -> some View {
        ZStack {
            let width = min(size.width, viewport.width)
            let height = min(size.height, viewport.height)
            let left = min(size.width - width, max(0, -imageFrame.minX))
            let top = min(size.height - height, max(0, -imageFrame.minY))
            let x = left + width * editor.split
            // Clip both images so translucent PNGs retain their original opacity.
            Image(decorative: source, scale: 1).resizable()
                .mask(alignment: .leading) { Rectangle().frame(width: x) }
            Image(decorative: visiblePhoto, scale: 1).resizable()
                .mask(alignment: .trailing) { Rectangle().frame(width: size.width - x) }
            Rectangle().fill(.white).frame(width: 2)
                .background(Color.black.opacity(contrast == .increased ? 1 : 0.45).padding(.horizontal, -1))
                .position(x: x, y: size.height / 2)
            let diameter = min(36, width, height)
            if diameter >= 24 {
                let center = min(left + width - diameter / 2, max(left + diameter / 2, x))
                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.black)
                    .frame(width: diameter, height: diameter).background(.white, in: Circle())
                    .shadow(radius: 3).position(x: center, y: top + height / 2)
            }
            if height >= 110 {
                HStack(spacing: 0) {
                    comparisonLabel(editor.comparison.rawValue)
                        .frame(width: x - left, alignment: .leading)
                    comparisonLabel("Edited")
                        .frame(width: left + width - x, alignment: .trailing)
                }.position(x: left + width / 2, y: top + 24)
            }
        }
    }

    private func comparisonLabel(_ title: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(title).font(.caption.bold()).fixedSize().padding(7)
                .background(.black.opacity(contrast == .increased ? 1 : 0.75), in: Capsule()).padding(.horizontal, 10)
            Color.clear.frame(width: 0, height: 0)
        }
    }

    private func photoGesture(_ size: CGSize, viewport: CGSize, reader: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("viewport"))
            .updating($dragging) { _, flag, _ in flag = true }
            .onChanged { drag in
                if !editor.showingExport { focused = true }
                if editor.peeking || editor.isPreparingMask { ignoreDrag = true }
                guard !ignoreDrag else { return }
                if marker != nil { marker = nil }
                let point = layout.sourcePoint(normalized(drag.location))
                if split {
                    let fraction = (drag.location.x - max(0, imageFrame.minX)) / max(1, min(size.width, viewport.width))
                    editor.split = min(0.975, max(0.025, fraction))
                } else if !editor.showingExport && !original && editor.painting {
                    cursor = CGPoint(x: drag.location.x - imageFrame.minX, y: drag.location.y - imageFrame.minY)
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
                guard editor.busy == nil, canFocus, !ignoreDrag, !original, !split, !editor.painting, panOrigin == nil
                else { return }
                if !radial && hypot(drag.translation.width, drag.translation.height) >= 5 { return }
                let point = layout.sourcePoint(normalized(drag.location))
                if radial {
                    marker = FocusMarker(point: point, phase: .radial)
                    return
                }
                let request = FocusMarker(point: point, phase: .selecting)
                marker = request
                editor.focus(point) { selected in
                    guard marker?.id == request.id else { return }
                    if selected {
                        marker?.phase = .selected
                        AccessibilityNotification.Announcement("Subject selected").post()
                    } else {
                        marker = nil
                        AccessibilityNotification.Announcement("No subject here. Use Radial Focus Here.").post()
                    }
                }
            }
    }

    private func move(dx: Double, dy: Double, announce: Bool = false) {
        if split {
            editor.split = min(1, max(0, editor.split + dx))
        } else if radial {
            let point = layout.displayPoint(editor.adjustments.center)
            let moved = CGPoint(x: min(1, max(0, point.x + dx)), y: min(1, max(0, point.y + dy)))
            editor.focus(layout.sourcePoint(moved))
            if announce { AccessibilityNotification.Announcement(photoPosition(moved)).post() }
        }
    }
}

private struct FocusMarker {
    enum Phase { case selecting, selected, radial }
    let id = UUID()
    let point: CGPoint
    var phase: Phase
}

private struct FocusFeedback: ViewModifier {
    let marker: FocusMarker
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false
    @State private var fading = false

    func body(content: Content) -> some View {
        let open = marker.phase != .radial && !settled
        content
            .scaleEffect(open && !reduceMotion ? 1.14 : 1)
            .opacity(fading ? 0 : (open && reduceMotion ? 0.75 : 1))
            .task(id: marker.phase) {
                guard marker.phase != .selecting else { return }
                do {
                    if marker.phase == .selected {
                        withAnimation(cueAnimation(0.14, reduced: reduceMotion)) { settled = true }
                        try await Task.sleep(for: .milliseconds(reduceMotion ? 90 : 140))
                    }
                    try await Task.sleep(for: .milliseconds(850))
                    withAnimation(cueAnimation(0.18, reduced: reduceMotion)) { fading = true }
                    try await Task.sleep(for: .milliseconds(reduceMotion ? 90 : 180))
                    dismiss()
                } catch {
                    // A new click or a different photo replaces the previous marker immediately.
                }
            }
    }
}

private struct ReceiptTransition: Transition {
    let reduced: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .offset(y: phase.isIdentity || reduced ? 0 : -6)
            .opacity(phase.isIdentity ? 1 : (reduced ? 0.75 : 0))
    }
}

private struct ExportReceipt: View {
    let url: URL
    let withoutDepth: Bool
    let dismiss: () -> Void
    private enum Item { case message, reveal, close }
    @FocusState private var focused: Item?
    @AccessibilityFocusState private var reading: Item?
    @State private var hovered = false
    @State private var remaining = Duration.seconds(6)
    @State private var started: ContinuousClock.Instant?

    private var paused: Bool { hovered || focused != nil || reading != nil }

    var body: some View {
        let result = withoutDepth ? "saved without depth" : "saved"
        let message = "\(url.lastPathComponent) \(result)"
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(result).fixedSize()
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(message)
            .accessibilityFocused($reading, equals: .message).help(message)
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
                dismiss()
            }
            .fixedSize().focused($focused, equals: .reveal).accessibilityFocused($reading, equals: .reveal)
            Button(action: dismiss) {
                Image(systemName: "xmark.circle.fill").frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Dismiss export confirmation")
            .focused($focused, equals: .close).accessibilityFocused($reading, equals: .close)
        }
        .padding(12).background(.regularMaterial, in: Capsule())
        .onAppear { AccessibilityNotification.Announcement(message).post() }
        .onHover { hovered = $0 }
        .task(id: paused) {
            if paused {
                if let started { remaining -= started.duration(to: .now) }
                started = nil
                return
            }
            started = .now
            try? await Task.sleep(for: remaining)
            if !Task.isCancelled && !paused { dismiss() }
        }
    }
}
