import SwiftUI

private enum StudioTab: String, CaseIterable {
    case portrait = "Portrait"
    case styles = "Styles"
    case corrections = "Adjustments"
    case print = "Print"

    var symbol: String {
        switch self {
        case .portrait: "viewfinder"
        case .styles: "square.on.square"
        case .corrections: "slider.horizontal.3"
        case .print: "photo.artframe"
        }
    }

    var title: String {
        switch self {
        case .portrait: "Focus"
        case .styles: "Looks"
        case .corrections: "Develop"
        case .print: "Print"
        }
    }
}

private enum StyleCollection: String, CaseIterable {
    case filters = "Filters"
    case recipes = "Recipes"
    case cameras = "Cameras"
    case profile = "Camera & Film"
    case saved = "Saved"

}

private enum InspectorPage: Hashable {
    case original, mask, export, portrait, adjust, print, printSettings
    case styles(StyleCollection)
}

// Window-local, including while the inspector is hidden. Nothing here changes photo history.
@MainActor @Observable final class InspectorSession {
    var adjustmentGroups: [String: Bool] = [:]
    var curveInput = 2
    var printMaterials = false
    var printLight = false
    var cameraFavorites = false
    var printFavorites = false
    var printSettings = false
    var showBackground = false
    var showContours = false
    var showBokeh = false
    var showDepth = false
    var deletedStyle: (style: SavedStyle, index: Int)?
    @ObservationIgnored fileprivate var anchors: [InspectorPage: UnitPoint] = [:]
}

struct Inspector: View {
    @ObservedObject var editor: Editor
    let automatic: Bool
    @Bindable var session: InspectorSession
    @AppStorage("Focale.personalStyles") private var savedData = Data()
    @AppStorage(SecretCode.preference) private var rollUnlocked = false
    @AppStorage("Focale.inspectorTab") private var tab = StudioTab.portrait
    @SceneStorage("Focale.styleCollection") private var collection = StyleCollection.filters
    @FocusState private var refineFocused: Bool
    @AccessibilityFocusState private var refineAXFocused: Bool
    @State private var returningToRefine = false
    @State private var requestedStyle: SavedStyle?
    @State private var naming = false
    @State private var newName = ""
    @State private var confirmingAfterglow = false
    @State private var hoveredTab: StudioTab?
    @FocusState private var focusedTab: StudioTab?

    private var styles: [SavedStyle]? { SavedStyle.library(from: savedData) }

    private var name: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func duplicate(_ name: String) -> Bool {
        PhotoRecipe.afterglow.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            || (SavedStyle.presets + (styles ?? [])).contains {
                $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            }
    }

    private var page: InspectorPage {
        if editor.showingExport { return .export }
        if editor.mode == .mask { return .mask }
        if editor.mode == .original { return .original }
        switch tab {
        case .portrait: return .portrait
        case .styles: return .styles(collection)
        case .corrections: return .adjust
        case .print: return session.printSettings ? .printSettings : .print
        }
    }

    var body: some View {
        let current = page
        let editing = current != .original && current != .mask && current != .export
        VStack(spacing: 0) {
            if editing {
                tabBar
                Divider()
                if tab == .styles || tab == .print { collectionBar }
            }
            pane(current).id(current)
            if editing {
                if current == .styles(.filters), editor.adjustments.development.filter != nil {
                    Divider()
                    FilterStrength(edits: $editor.adjustments) { editing in
                        if editing { editor.beginGesture() } else { editor.endGesture() }
                    }
                    .padding(.horizontal, 22).padding(.vertical, 12)
                }
                if current == .print || current == .styles(.cameras) {
                    StyleSelection(editor: editor, printGallery: current == .print)
                }
                Divider()
                editingFooter
            } else if current == .export {
                Divider()
                ExportFooter(editor: editor).padding(.horizontal, 22).padding(.vertical, 14)
            }
        }
        .background(.regularMaterial)
        .alert(
            "Apply \(requestedStyle?.name ?? "Style")?",
            isPresented: Binding(get: { requestedStyle != nil }, set: { if !$0 { requestedStyle = nil } }),
            presenting: requestedStyle
        ) { style in
            Button("Apply Full Look") { editor.adjustments = style.applying(to: editor.adjustments) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(
                "This replaces the camera, print, portrait settings and adjustments. Your crop, mask and focus point stay in place."
            )
        }
        .alert("Apply Afterglow 400?", isPresented: $confirmingAfterglow) {
            Button("Apply Full Look") {
                editor.adjustments.development = editor.adjustments.development.applying(.afterglow)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces your camera, print and manual adjustments. Your portrait settings stay in place.")
        }
        .alert("Save Style", isPresented: $naming) {
            TextField("Style name", text: $newName)
            Button("Save") { persist { $0.append(SavedStyle(name, from: editor.adjustments)) } }
                .disabled(name.isEmpty || duplicate(name) || name.count > 40 || name.contains(where: \.isNewline))
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                duplicate(name)
                    ? "A style with this name already exists."
                    : name.count > 40
                        ? "Use up to 40 characters."
                        : "A style saves the look and portrait settings. Each photo keeps its own crop, mask, and focus point."
            )
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(StudioTab.allCases, id: \.self) { tool in
                let selected = tool == tab
                Button {
                    tab = tool
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: tool.symbol)
                            .font(.system(size: 17, weight: .medium))
                            .frame(height: 21)
                        Text(tool.title).font(.callout.weight(.medium))
                    }
                    .foregroundStyle(selected ? Color.focaleAccent : Color.primary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background {
                        if hoveredTab == tool {
                            RoundedRectangle(cornerRadius: 9).fill(.quaternary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($focusedTab, equals: tool)
                .onHover { inside in
                    if inside { hoveredTab = tool } else if hoveredTab == tool { hoveredTab = nil }
                }
                .accessibilityLabel(tool.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) {
                    if selected { Capsule().fill(.tint).frame(height: 3).padding(.horizontal, 8) }
                }
            }
        }
        .padding(.horizontal, 12)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { key in
            let tabs = StudioTab.allCases
            guard let focusedTab, let i = tabs.firstIndex(of: focusedTab) else { return .ignored }
            let target = tabs[(i + (key.key == .rightArrow ? 1 : -1) + tabs.count) % tabs.count]
            self.focusedTab = target
            tab = target
            return .handled
        }
    }

    private var collectionBar: some View {
        VStack(spacing: 14) {
            if tab == .styles {
                InspectorSegments(
                    title: "Looks collection",
                    selection: Binding(
                        get: { collection == .profile ? StyleCollection.cameras : collection },
                        set: { collection = $0 }),
                    options: [(.filters, "Filters"), (.cameras, "Cameras"), (.recipes, "Recipes"), (.saved, "Saved")])
                if collection == .cameras || collection == .profile {
                    HStack {
                        Button {
                            collection = collection == .profile ? .cameras : .profile
                        } label: {
                            if collection == .profile {
                                Label("Camera Presets", systemImage: "chevron.left")
                            } else {
                                Label("Camera & Film", systemImage: "slider.horizontal.3")
                            }
                        }
                        .buttonStyle(.borderless)
                        Spacer()
                        if collection == .cameras {
                            StyleSwitcher(session: session, printGallery: false)
                        }
                    }
                    .frame(minHeight: 25)
                }
            } else {
                StyleSwitcher(session: session, printGallery: true)
            }
        }
        .padding(.horizontal, 22).padding(.top, 18)
    }

    private var editingFooter: some View {
        HStack(spacing: 12) {
            Menu("Edit Summary", systemImage: "square.stack.3d.up") {
                summaryItems
                Divider()
                Toggle("Background Blur", isOn: $editor.adjustments.portraitEnabled)
            }
            .menuStyle(.borderlessButton).fixedSize()
            .help("Review the current edit and jump to a tool")
            Spacer(minLength: 0)
            if editor.showClipping && tab != .corrections {
                Button("Hide Clipping", systemImage: "exclamationmark.triangle.fill") {
                    editor.showClipping = false
                }
                .buttonStyle(.borderless).labelStyle(.iconOnly)
                .help("Hide clipping indicators in the preview")
            }
            Button("Reset All", systemImage: "arrow.counterclockwise", action: editor.reset)
                .buttonStyle(.borderless)
                .disabled(editor.adjustments == Adjustments(radial: !automatic))
                .help("Reset all adjustments (⇧⌘R). Undo with ⌘Z.")
        }
        .font(.callout)
        .frame(height: 46).padding(.horizontal, 22)
    }

    @ViewBuilder private var summaryItems: some View {
        let a = editor.adjustments
        let d = a.development
        let focus = a.radial ? "Radial" : "Subject"
        let blur = a.portraitEnabled ? Aperture.reading(a.aperture) : "Blur off"
        let printName =
            d.printing.map { p in
                (p.look?.name ?? (p.frame == .none ? "Custom" : p.frame.name)) + " · \(Int(p.intensity))%"
            } ?? "No print"
        let profile =
            d.camera == .neutral && d.film == .neutral
            ? "Neutral" : "\(d.camera.name) · \(d.film.name) · \(Int(d.intensity))%"
        let manual = AdjustmentGroup.allCases.filter { $0.resetting(a) != a }
        Button(a.needsFocus ? "Focus · \(focus) · \(blur)" : "Focus · Blur off", systemImage: StudioTab.portrait.symbol)
        { tab = .portrait }
        if let filter = d.filter {
            Button("Filter · \(filter.name) · \(Int(filter.intensity))%", systemImage: "camera.filters") {
                collection = .filters
                tab = .styles
            }
        }
        Button("Looks · \(profile)", systemImage: StudioTab.styles.symbol) {
            collection = .profile
            tab = .styles
        }
        Button(
            "Develop · \(manual.isEmpty ? "No adjustments" : manual.count == 1 ? manual[0].rawValue : "\(manual.count) adjusted groups")",
            systemImage: StudioTab.corrections.symbol
        ) { tab = .corrections }
        Button("Print · \(printName)", systemImage: StudioTab.print.symbol) {
            session.printSettings = true
            tab = .print
        }
    }

    private func pane(_ page: InspectorPage) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch page {
                    case .export:
                        StudioExport(editor: editor, scroll: reader)
                    case .mask:
                        brushControls
                        Divider()
                        focusControls
                        edgeControls
                    case .original:
                        Label("Original Photo", systemImage: "photo").font(.headline)
                        Text("You’re viewing the original with the current crop. Switch to Edited to make changes.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Back to Edited") { editor.mode = .portrait }
                    case .styles(.filters):
                        if let engine = editor.engine {
                            FilterBrowser(engine: engine, edits: $editor.adjustments)
                        }
                    case .styles(.saved):
                        savedStyles
                    case .styles(.recipes):
                        RecipeGallery(editor: editor)
                    case .print, .printSettings, .styles(.cameras), .styles(.profile):
                        StudioStyles(
                            editor: editor, session: session, printGallery: tab == .print,
                            cameraSettings: collection == .profile
                        ) {
                            confirmingAfterglow = true
                        }
                    case .adjust:
                        StudioControls(editor: editor, session: session)
                    case .portrait:
                        portraitControls
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22).padding(.vertical, 20)
                .onGeometryChange(for: CGFloat.self) { content in
                    guard let viewport = content.bounds(of: .scrollView), content.size.height > viewport.height
                    else { return 0 }
                    return min(1, max(0, viewport.minY / (content.size.height - viewport.height)))
                } action: { fraction in
                    session.anchors[page] = UnitPoint(x: 0.5, y: fraction)
                }
            }
            .defaultScrollAnchor(session.anchors[page] ?? .top)
        }
    }

    private func restore(_ style: SavedStyle, at index: Int) {
        guard !duplicate(style.name) else {
            editor.error = "A style named “\(style.name)” already exists. Your library is unchanged."
            return
        }
        persist { $0.insert(style, at: min(index, $0.count)) }
    }

    private func persist(
        keeping deleted: (style: SavedStyle, index: Int)? = nil, _ edit: (inout [SavedStyle]) -> Void
    ) {
        guard var list = styles else {
            editor.error = "Focale couldn’t read your saved styles. Your existing data is unchanged."
            return
        }
        edit(&list)
        do {
            savedData = try JSONEncoder().encode(list)
            session.deletedStyle = deleted
        } catch {
            editor.error = "Couldn’t save styles."
        }
    }

    @ViewBuilder private var savedStyles: some View {
        HStack {
            Text("My Styles").font(.headline)
            Spacer()
            Button("Save Style…") {
                newName = ""
                naming = true
            }.disabled(styles == nil)
        }
        if let deleted = session.deletedStyle {
            HStack {
                Text("Style deleted")
                Button("Restore") { restore(deleted.style, at: deleted.index) }
                    .buttonStyle(.link)
                    .accessibilityLabel("Restore \(deleted.style.name)")
                    .help("Restore \(deleted.style.name)")
            }
        }
        if let styles {
            Text("Save the look and portrait settings. Each photo keeps its own crop, mask and focus point.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(styles, id: \.name) { style in
                HStack {
                    Button(style.name) { requestedStyle = style }.buttonStyle(.link)
                    Spacer()
                    Button("Delete \(style.name)", systemImage: "trash", role: .destructive) {
                        guard let index = self.styles?.firstIndex(of: style) else { return }
                        persist(keeping: (style, index)) { $0.remove(at: index) }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).help("Delete \(style.name)")
                }
            }
        } else {
            Text("Saved styles unavailable. Your library is unchanged.").foregroundStyle(.secondary)
        }
        Divider()
        Text("Portrait Presets").font(.headline)
        HStack {
            ForEach(SavedStyle.presets, id: \.name) { style in
                Button(style.name) { editor.adjustments = style.applying(to: editor.adjustments) }
            }
        }
        if rollUnlocked {
            Divider()
            Text(PhotoRecipe.afterglow.family).font(.headline)
            Button("\(PhotoRecipe.afterglow.name)…") { confirmingAfterglow = true }
        }
    }

    @ViewBuilder private var portraitControls: some View {
        let a = editor.adjustments
        focusControls
        Divider()
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Background Blur").font(.headline)
                Spacer()
                Toggle("Background Blur", isOn: $editor.adjustments.portraitEnabled)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            .help("Toggle blur without changing your focus, background color or flash")
            if a.portraitEnabled {
                Aperture(value: $editor.adjustments.aperture, editor: editor)
            } else {
                Text("Turn on blur to adjust aperture, depth and bokeh.")
                    .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
        if !editor.depthAvailable && !editor.depthLoading && a.needsExportDepth {
            Button("Retry Depth Analysis", action: editor.retryDepth).buttonStyle(.link)
        }
        Divider()
        VStack(alignment: .leading, spacing: 14) {
            if a.portraitEnabled {
                InspectorDisclosure(
                    title: "Depth", symbol: "square.3.layers.3d", isExpanded: $session.showDepth,
                    summary: a.usesDepth && editor.depthAvailable
                        ? "Auto" : editor.depthLoading && a.usesDepth ? "Analyzing…" : "Uniform"
                ) {
                    InspectorSegments(
                        title: "Depth", selection: $editor.adjustments.depthEnabled,
                        options: [(true, "Auto"), (false, "Uniform")]
                    )
                    .help("Auto varies the blur with distance from the focus point.")
                    if a.depthEnabled {
                        slider("Progression", \.progression, 0...100)
                            .help("At 0%, blur is uniform. Increase this value for more separation between depths.")
                    }
                }
                InspectorDisclosure(
                    title: "Bokeh", symbol: "circle.hexagongrid", isExpanded: $session.showBokeh,
                    summary: a.bokeh.name
                ) {
                    InspectorSegments(
                        title: "Bokeh", selection: $editor.adjustments.bokeh,
                        options: BokehStyle.allCases.map { ($0, $0.name) }
                    )
                    .help("Choose how bright spots look in the background")
                    slider("Highlights", \.highlights, 0...100)
                }
            }
            InspectorDisclosure(
                title: "Background", symbol: "mountain.2", isExpanded: $session.showBackground,
                summary: a.hasBackgroundEdits ? "Adjusted" : nil
            ) {
                slider("Exposure", \.exposure, -2...2, step: 0.1, unit: " EV")
                slider("Warmth", \.warmth, -100...100)
                slider("Saturation", \.saturation, 0...160)
                slider("Vignette", \.vignette, 0...100)
            }
            edgeControls
        }
    }

    @ViewBuilder private var brushControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mask Preview").font(.headline)
            InspectorSegments(
                title: "Mask Preview", selection: $editor.showBlur,
                options: [(false, "In Focus"), (true, "Blur Strength")])
            Text(editor.showBlur ? "Brighter areas have more blur." : "Blue marks the areas that stay sharp.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        Divider()
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Brush").font(.headline)
                Spacer()
                Button("Clear Strokes") { editor.adjustments.strokes.removeAll() }
                    .disabled(editor.adjustments.strokes.isEmpty)
                    .help("Clear all brush strokes. Undo with ⌘Z.")
            }
            InspectorSegments(
                title: "Mask tool", selection: $editor.tool,
                options: MaskTool.allCases.map { ($0, $0.rawValue) }
            )
            .accessibilityHint(brushHint)
            Text(brushHint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if editor.painting {
                StudioSlider(label: "Brush Size", value: $editor.brushSize, range: 1...25, reset: 6)
                Text("Hold ⌥ as you start a stroke to reverse the brush.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var brushHint: String {
        switch editor.tool {
        case .select:
            return editor.adjustments.radial ? "Drag the focus area on the photo." : "Click a subject to keep it sharp."
        case .sharp: return "Paint over details you want to keep sharp."
        case .blur: return "Paint over areas you want to soften."
        }
    }

    private var focusControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(automatic ? "Focus Area" : "Radial Focus").font(.headline)
                Spacer()
                if editor.mode != .mask {
                    Button("Refine Mask", systemImage: "paintbrush") {
                        returningToRefine = true
                        editor.beginMask()
                    }
                    .help("Refine the mask with a brush (⌘4)")
                    .focused($refineFocused)
                    .accessibilityFocused($refineAXFocused)
                    .onAppear {
                        guard returningToRefine else { return }
                        returningToRefine = false
                        refineFocused = true
                        refineAXFocused = true
                    }
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                if automatic {
                    InspectorSegments(
                        title: "Focus area", selection: $editor.adjustments.radial,
                        options: [(false, "Subject"), (true, "Radial")]
                    )
                    .onChange(of: editor.adjustments.radial) { _, _ in editor.tool = .select }
                }
                if editor.mode != .mask || !automatic {
                    Text(focusHint).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if editor.adjustments.radial {
                slider("Radius", \.radius, 5...90)
            }
        }
    }

    private var edgeControls: some View {
        InspectorDisclosure(
            title: "Edges & Foreground", symbol: "circle.dotted", isExpanded: $session.showContours
        ) {
            if !editor.adjustments.radial {
                slider("Edge Offset", \.edge, -15...15, unit: "")
            }
            slider("Edge Softness", \.softness, 0...20, unit: "")
            slider("Sharp Foreground", \.foreground, 0...75)
                .help("Choose how much of the bottom of the photo stays sharp.")
        }
    }

    private var focusHint: String {
        if editor.mode == .split { return "Switch to Edited to move the focus point." }
        if editor.mode == .mask { return "No subject detected. Using radial focus." }
        if !editor.adjustments.needsFocus { return "Use Refine Mask to preview the focus area." }
        if !automatic { return "No subject detected. Drag the focus area on the photo." }
        return editor.adjustments.radial
            ? "Drag the focus area on the photo." : "Click the subject you want to keep sharp."
    }

    private func slider(
        _ label: String, _ key: WritableKeyPath<Adjustments, Double>, _ range: ClosedRange<Double>,
        step: Double = 1, unit: String = "%"
    ) -> some View {
        StudioSlider(
            label: label, value: $editor.adjustments[dynamicMember: key], range: range,
            reset: Adjustments()[keyPath: key], step: step, unit: unit, editor: editor)
    }
}

struct StudioSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let reset: Double
    var step: Double = 1
    var unit: String = "%"
    var editor: Editor?

    var body: some View {
        let current =
            value.formatted(
                .number
                    .precision(.fractionLength(step < 1 ? 1 : 0))) + unit
        VStack(spacing: 6) {
            HStack {
                Text(label).foregroundStyle(Color(nsColor: .labelColor))
                Spacer()
                Text(current).monospacedDigit().foregroundStyle(value == reset ? Color.secondary : Color.primary)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { value = reset }
            .help("Double-click to reset this adjustment")
            Slider(
                value: Binding(
                    get: { value },
                    set: { value = min(range.upperBound, max(range.lowerBound, ($0 / step).rounded() * step)) }),
                in: range
            ) {
                Text(label)
            } onEditingChanged: { editing in
                if editing { editor?.beginGesture() } else { editor?.endGesture() }
            }
            .labelsHidden().accessibilityValue(current)
            .accessibilityAction(named: "Reset") { value = reset }
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = reset })
            .overlay {
                GeometryReader { track in
                    let fraction = (reset - range.lowerBound) / (range.upperBound - range.lowerBound)
                    Capsule().fill(.secondary)
                        .frame(width: 1.5, height: 4)
                        .position(x: 8 + (track.size.width - 16) * fraction, y: track.size.height - 1)
                }
                .accessibilityHidden(true).allowsHitTesting(false)
            }
        }
    }
}

private struct Aperture: View {
    @Binding var value: Double
    let editor: Editor
    @GestureState private var sliding = false
    private let marks = [1.4, 2, 2.8, 4, 5.6, 8, 11, 16]
    private func position(_ n: Double) -> Double { log(n / 1.4) / log(16 / 1.4) }
    private func tick(_ i: Int) -> Double {
        let index = i / 6
        let start = position(marks[index])
        guard i % 6 != 0 else { return start }
        return start + (position(marks[index + 1]) - start) * Double(i % 6) / 6
    }
    static func reading(_ value: Double) -> String {
        "ƒ/" + value.formatted(.number.precision(.fractionLength(1)))
    }
    private var reading: String { Self.reading(value) }
    private func set(_ newValue: Double) {
        value = min(16, max(1.4, (newValue * 10).rounded() / 10))
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Aperture")
                Spacer()
                Text(reading).font(.system(size: 21, weight: .medium, design: .rounded))
                    .monospacedDigit().foregroundStyle(.tint)
                    .onTapGesture(count: 2) { set(Adjustments().aperture) }
                    .help("Double-click to reset the aperture")
            }
            GeometryReader { geo in
                let span = max(1, geo.size.width - 24)
                ZStack(alignment: .topLeading) {
                    ForEach(0...42, id: \.self) { i in
                        let fraction = tick(i)
                        Capsule().fill(.secondary.opacity(i % 6 == 0 ? 0.95 : 0.42))
                            .frame(width: i % 6 == 0 ? 1.5 : 1, height: i % 6 == 0 ? 18 : 10)
                            .position(x: 12 + span * fraction, y: 14)
                    }
                    ForEach(marks.indices, id: \.self) { i in
                        Text(marks[i].formatted(.number))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .position(x: 12 + span * position(marks[i]), y: 36)
                    }
                    Capsule().fill(.primary).frame(width: 4, height: 2)
                        .position(x: 12 + span * position(Adjustments().aperture), y: 26)
                    Capsule().fill(.tint).frame(width: 4, height: 28)
                        .position(x: 12 + span * position(value), y: 14)
                }.contentShape(Rectangle())
                    .simultaneousGesture(TapGesture(count: 2).onEnded { set(Adjustments().aperture) })
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .updating($sliding) { _, flag, _ in flag = true }
                            .onChanged {
                                editor.beginGesture()
                                let x = $0.location.x - 12
                                set(1.4 * pow(16 / 1.4, x / span))
                            }.onEnded { _ in editor.endGesture() })
            }.frame(height: 44)
        }
        .onChange(of: sliding) { _, active in if !active { editor.endGesture() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aperture").accessibilityValue(reading)
        .accessibilityAction(named: "Reset") { set(Adjustments().aperture) }
        .accessibilityAdjustableAction { set(value + ($0 == .increment ? 0.1 : -0.1)) }
        .focusable()
        .onKeyPress(.leftArrow) {
            set(value - 0.1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            set(value + 0.1)
            return .handled
        }
        .help("Lower values increase blur. Drag the slider or use the arrow keys.")
    }
}
