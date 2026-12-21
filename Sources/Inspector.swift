import SwiftUI

private enum StudioTab: String, CaseIterable {
    case styles = "Styles"
    case corrections = "Adjustments"
    case portrait = "Portrait"
    case export = "Export"
}

// Window-local, including while the inspector is hidden. Nothing here changes photo history.
@MainActor @Observable final class InspectorSession {
    var adjustmentGroups: [String: Bool] = [:]
    var curveInput = 2
    var printMaterials = false
    var printLight = false
    var onlyFavorites = false
    var showContours = false
    var showBokeh = false
    var deletedStyle: (style: SavedStyle, index: Int)?
    @ObservationIgnored var focusedExportRequest = 0
    @ObservationIgnored fileprivate var anchors: [StudioTab: UnitPoint] = [:]
}

struct Inspector: View {
    @ObservedObject var editor: Editor
    let automatic: Bool
    @Bindable var session: InspectorSession
    @AppStorage("Focale.personalStyles") private var savedData = Data()
    @AppStorage(SecretCode.preference) private var rollUnlocked = false
    @SceneStorage("Focale.inspectorTab") private var tab = StudioTab.styles
    @State private var naming = false
    @State private var newName = ""
    @State private var confirmingAfterglow = false

    private var styles: [SavedStyle]? { SavedStyle.library(from: savedData) }

    private var name: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func duplicate(_ name: String) -> Bool {
        PhotoRecipe.afterglow.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            || (SavedStyle.presets + (styles ?? [])).contains {
                $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            }
    }

    var body: some View {
        let page: StudioTab? = editor.mode == .mask || editor.mode == .original ? nil : tab
        VStack(spacing: 0) {
            if page != nil {
                VStack(spacing: 12) {
                    Picker("Tools", selection: $tab) {
                        ForEach(StudioTab.allCases, id: \.self) { tool in
                            Text(tool == .corrections ? "Adjust" : tool.rawValue)
                                .accessibilityLabel(tool.rawValue).tag(tool)
                        }
                    }.labelsHidden().pickerStyle(.segmented).controlSize(.small)
                        .frame(maxWidth: .infinity)
                    HStack(spacing: 10) {
                        Toggle("Blur", isOn: $editor.adjustments.portraitEnabled)
                            .toggleStyle(.switch).controlSize(.small)
                            .help("Toggle blur without changing the background color or flash")
                        Spacer(minLength: 0)
                        styleMenu
                        Button(
                            "Reset Adjustments", systemImage: "arrow.counterclockwise", action: editor.reset
                        )
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                        .help("Reset all adjustments (⇧⌘R)")
                    }.padding(.horizontal, 4)
                    if let deleted = session.deletedStyle {
                        HStack(spacing: 5) {
                            Text("Style deleted ·")
                            Button("Restore") { restore(deleted.style, at: deleted.index) }
                                .buttonStyle(.link)
                                .accessibilityLabel("Restore \(deleted.style.name)")
                                .help("Restore \(deleted.style.name)")
                            Spacer(minLength: 0)
                        }.font(.callout).padding(.horizontal, 4)
                    }
                    if editor.showClipping && tab != .corrections {
                        HStack {
                            Text("Clipping indicators").foregroundStyle(.secondary)
                            Spacer()
                            Button("Hide") { editor.showClipping = false }.buttonStyle(.link)
                        }
                        .font(.callout).padding(.horizontal, 4)
                        .help("The red and blue indicators appear only in the preview.")
                    }
                }.padding(14)
                Divider()
            }
            pane(page).id(page)
            if page != nil {
                Divider()
                StudioOutputBar(editor: editor, showingExport: tab == .export) { tab = .export }
                    .padding(.horizontal, 18).padding(.vertical, 12)
            }
        }
        .frame(width: 300)
        .background(.regularMaterial)
        .onChange(of: editor.exportValidationRequest, initial: true) {
            if editor.exportValidationRequest != session.focusedExportRequest {
                tab = .export
            }
        }
        .alert("Apply Afterglow 400?", isPresented: $confirmingAfterglow) {
            Button("Apply Full Look") {
                editor.mode = .portrait
                editor.adjustments.development = editor.adjustments.development.applying(.afterglow)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Full look · replaces adjustments and print")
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

    private func pane(_ page: StudioTab?) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if editor.mode == .mask {
                        brushControls
                        Divider()
                        focusControls
                    } else if editor.mode == .original {
                        Label("Original Photo", systemImage: "photo").font(.headline)
                        Text("Switch to Edited to adjust your photo.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Back to Edited") { editor.mode = .portrait }
                    } else {
                        switch tab {
                        case .styles:
                            StudioStyles(editor: editor, session: session) { confirmingAfterglow = true }
                        case .corrections:
                            StudioControls(editor: editor, session: session)
                        case .portrait:
                            portraitControls
                        case .export:
                            StudioExport(editor: editor, session: session, scroll: reader)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 14)
                .onGeometryChange(for: CGFloat.self) { content in
                    guard let viewport = content.bounds(of: .scrollView), content.size.height > viewport.height
                    else { return 0 }
                    return min(1, max(0, viewport.minY / (content.size.height - viewport.height)))
                } action: { fraction in
                    if let page { session.anchors[page] = UnitPoint(x: 0.5, y: fraction) }
                }
            }
            .defaultScrollAnchor(page.flatMap { session.anchors[$0] } ?? .top)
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

    private var styleMenu: some View {
        Menu {
            ForEach(SavedStyle.presets, id: \.name) { style in
                Button(style.name) { apply(style) }
            }
            if rollUnlocked {
                Section(PhotoRecipe.afterglow.family) {
                    Button("\(PhotoRecipe.afterglow.name)…") { confirmingAfterglow = true }
                }
            }
            if let styles, !styles.isEmpty {
                Section("My Styles") {
                    ForEach(styles, id: \.name) { style in
                        Button(style.name) { apply(style) }
                    }
                }
            }
            Divider()
            if styles == nil {
                Text("Saved styles unavailable")
            } else {
                Button("Save Style…") {
                    newName = ""
                    naming = true
                }
            }
            if let styles, !styles.isEmpty {
                Menu("Delete Style") {
                    ForEach(styles, id: \.name) { style in
                        Button(style.name, role: .destructive) {
                            guard let index = self.styles?.firstIndex(of: style) else { return }
                            persist(keeping: (style, index)) { $0.remove(at: index) }
                        }
                    }
                }
            }
        } label: {
            Label("My Styles", systemImage: "wand.and.stars")
        }
        .fixedSize().help("Apply or save a style")
    }

    private func apply(_ style: SavedStyle) {
        editor.mode = .portrait
        editor.adjustments = style.applying(to: editor.adjustments)
    }

    @ViewBuilder private var portraitControls: some View {
        if editor.adjustments.portraitEnabled {
            Aperture(value: $editor.adjustments.aperture, editor: editor)
            Divider()
            depthControls
            Divider()
            focusControls
        } else {
            Label("Blur Off", systemImage: "camera.aperture").font(.headline)
            Text("Background and flash settings still apply.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Turn On Blur") { editor.adjustments.portraitEnabled = true }
            Divider()
        }
        if !editor.depthAvailable && !editor.depthLoading && editor.adjustments.needsExportDepth {
            Button("Retry Analysis", action: editor.retryDepth)
                .buttonStyle(.link).frame(maxWidth: .infinity, alignment: .leading)
        }
        DisclosureGroup(
            editor.adjustments.portraitEnabled ? "Bokeh and Background" : "Background", isExpanded: $session.showBokeh
        ) {
            VStack(spacing: 12) {
                if editor.adjustments.portraitEnabled {
                    Picker("Bokeh", selection: $editor.adjustments.bokeh) {
                        ForEach(BokehStyle.allCases, id: \.self) { Text($0.name).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented)
                        .help("Choose how bright spots look in the background")
                    slider("Bokeh Highlights", \.highlights, 0...100)
                }
                slider("Exposure", \.exposure, -2...2, step: 0.1, unit: " EV")
                slider("Warmth", \.warmth, -100...100)
                slider("Saturation", \.saturation, 0...160)
                slider("Vignette", \.vignette, 0...100)
            }.padding(.top, 8)
        }
        if !editor.adjustments.portraitEnabled && editor.adjustments.needsFocus {
            Divider()
            focusControls
        }
    }

    private var depthControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Label("Depth", systemImage: "square.3.layers.3d").font(.headline).fixedSize()
                Spacer(minLength: 0)
                Picker("Depth", selection: $editor.adjustments.depthEnabled) {
                    Text("Auto").tag(true)
                    Text("Uniform").tag(false)
                }
                .labelsHidden().pickerStyle(.segmented).controlSize(.small)
                .help("Auto varies the blur with distance from the focus point.")
            }
            if editor.adjustments.depthEnabled {
                slider("Progression", \.progression, 0...100)
                    .help("At 0%, blur is uniform. Increase this value for more separation between depths.")
            }
        }
    }

    private var brushControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mask", systemImage: "paintbrush").font(.headline)
                Spacer()
                Button("Done") { editor.mode = .portrait }.buttonStyle(.borderedProminent)
            }
            Picker("Mask View", selection: $editor.showBlur) {
                Text("In Focus").tag(false)
                Text("Blur Strength").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            Text(
                editor.showBlur
                    ? "Brighter areas have more blur."
                    : "Blue marks the areas that stay sharp."
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            Picker("Tool", selection: $editor.tool) {
                ForEach(MaskTool.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented)
            if editor.painting {
                VStack(alignment: .leading, spacing: 4) {
                    StudioSlider(label: "Brush Size", value: $editor.brushSize, range: 1...25, reset: 6)
                    Text("Hold ⌥ when starting a stroke to reverse the brush.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button("Clear Brush Strokes") { editor.adjustments.strokes.removeAll() }
                .disabled(editor.adjustments.strokes.isEmpty)
        }
    }

    @ViewBuilder private var focusControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("Focus", systemImage: "viewfinder").font(.headline)
                Spacer()
                if editor.mode != .mask {
                    Button {
                        editor.tool = .sharp
                        editor.mode = .mask
                    } label: {
                        Label("Refine", systemImage: "paintbrush")
                    }
                    .buttonStyle(.link).help("Refine the mask with a brush")
                }
            }
            if automatic {
                Picker("Focus", selection: $editor.adjustments.radial) {
                    Text("Subject").tag(false)
                    Text("Radial").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                    .onChange(of: editor.adjustments.radial) { _, _ in editor.tool = .select }
            }
            if !editor.painting {
                Text(focusHint)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        if editor.adjustments.radial {
            slider("Radius", \.radius, 5...90)
        }
        Divider()
        DisclosureGroup("Edges and Foreground", isExpanded: $session.showContours) {
            VStack(spacing: 12) {
                if !editor.adjustments.radial {
                    slider("Edge Offset", \.edge, -15...15, unit: "")
                }
                slider("Edge Softness", \.softness, 0...20, unit: "")
                slider("Sharp Foreground", \.foreground, 0...75)
                    .help("Choose how much of the bottom of the photo stays sharp.")
            }.padding(.top, 8)
        }
    }

    private var focusHint: String {
        if editor.mode == .split { return "Drag the divider to compare." }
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
                .number.locale(Locale(identifier: "en_US"))
                    .precision(.fractionLength(step < 1 ? 1 : 0))) + unit
        VStack(spacing: 2) {
            HStack {
                Text(label).foregroundStyle(Color(nsColor: .labelColor))
                Spacer()
                Text(current).foregroundStyle(Color(nsColor: .secondaryLabelColor)).monospacedDigit()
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
    private var reading: String {
        "ƒ " + value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(1)))
    }
    private func set(_ newValue: Double) {
        value = min(16, max(1.4, (newValue * 10).rounded() / 10))
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Label("Aperture", systemImage: "camera.aperture").font(.headline)
                Spacer()
                Text(reading).font(.system(size: 23, weight: .medium, design: .rounded))
                    .monospacedDigit().foregroundStyle(.tint)
                    .onTapGesture(count: 2) { set(Adjustments().aperture) }
                    .help("Double-click to reset the aperture")
            }
            GeometryReader { geo in
                let span = geo.size.width - 18
                ZStack(alignment: .topLeading) {
                    ForEach(0...42, id: \.self) { i in
                        let fraction = i % 6 == 0 ? position(marks[i / 6]) : Double(i) / 42
                        Capsule().fill(.secondary.opacity(i % 6 == 0 ? 0.95 : 0.42))
                            .frame(width: i % 6 == 0 ? 1.5 : 1, height: i % 6 == 0 ? 18 : 10)
                            .position(x: 9 + span * fraction, y: 14)
                    }
                    ForEach(marks.indices, id: \.self) { i in
                        Text(marks[i].formatted(.number.locale(Locale(identifier: "en_US"))))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .position(x: 9 + span * position(marks[i]), y: 36)
                    }
                    Capsule().fill(.primary).frame(width: 4, height: 2)
                        .position(x: 9 + span * position(Adjustments().aperture), y: 26)
                    Capsule().fill(.tint).frame(width: 4, height: 28)
                        .position(x: 9 + span * position(value), y: 14)
                }.contentShape(Rectangle())
                    .simultaneousGesture(TapGesture(count: 2).onEnded { set(Adjustments().aperture) })
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .updating($sliding) { _, flag, _ in flag = true }
                            .onChanged {
                                editor.beginGesture()
                                let x = $0.location.x - 9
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
