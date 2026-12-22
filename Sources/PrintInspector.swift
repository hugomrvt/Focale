import SwiftUI

struct PrintInspector: View {
    @ObservedObject var editor: Editor
    @Bindable var session: InspectorSession
    @State private var shuffledSeed: Int?
    private var current: PrintSettings { editor.adjustments.development.printSettings }
    private var active: Bool { editor.adjustments.development.printing != nil }
    private var defaults: PrintSettings { current.look?.settings ?? PrintSettings() }
    private var comparing: Bool { editor.mode == .split && editor.comparison == .noPrint }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if active {
                HStack(spacing: 14) {
                    Text(current.look?.name ?? "Custom Print").font(.headline)
                    Spacer()
                    Button(
                        comparing ? "Exit Comparison" : "Compare Without Print",
                        systemImage: comparing ? "rectangle.split.2x1.fill" : "rectangle.split.2x1"
                    ) {
                        if comparing {
                            editor.mode = .portrait
                        } else {
                            editor.comparison = .noPrint
                            editor.mode = .split
                        }
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .help(comparing ? "Exit Comparison" : "Compare with and without the print")
                    Button("Remove Print") { editor.adjustments.development.printing = nil }
                        .buttonStyle(.borderless)
                        .help("Remove the entire print, including its textures and frame")
                }
                control("Print Intensity", \.intensity)
                Divider()
            } else {
                Text("Add a frame or texture without a print.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("Frame")
                Spacer()
                Picker("Frame", selection: $editor.adjustments.development.printSettings.frame) {
                    ForEach(PrintFrame.allCases, id: \.self) { Text($0.name).tag($0) }
                }.labelsHidden()
                    .help("Choose No Frame to remove only the border")
            }
            if current.frame != .none {
                control("Frame Width", \.width)
            }
            InspectorDisclosure(
                title: "Grain and Textures", symbol: "circle.hexagongrid", isExpanded: $session.printMaterials
            ) {
                control("Print Grain", \.grain)
                control("Paper", \.paper)
                control("Dust", \.dust)
                control("Scratches", \.scratches)
                let changed = shuffledSeed == current.seed
                Button {
                    let seed = (current.seed &+ 1) & 0x7fff
                    editor.adjustments.development.printSettings.seed = seed
                    shuffledSeed = seed
                    AccessibilityNotification.Announcement("Texture pattern changed").post()
                } label: {
                    Label(
                        changed ? "Texture pattern changed" : "Shuffle Pattern",
                        systemImage: changed ? "checkmark" : "shuffle"
                    )
                    .frame(maxWidth: .infinity)
                }
                .accessibilityLabel("Shuffle Pattern")
                .disabled(current.paper + current.dust + current.scratches == 0)
                .help("Move fibers, dust, and scratches without changing their intensity")
                .task(id: shuffledSeed) {
                    guard shuffledSeed != nil else { return }
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { shuffledSeed = nil }
                }
            }
            InspectorDisclosure(title: "Tone and Motion", symbol: "light.max", isExpanded: $session.printLight) {
                if current.look != nil { control("Print Color", \.color) }
                control("Bloom", \.bloom)
                control("Halation", \.halation)
                control("Motion Blur", \.motion)
                if current.motion > 0 { control("Angle", \.angle, -90...90, unit: "°") }
            }
        }
    }

    private func control(
        _ title: String, _ key: WritableKeyPath<PrintSettings, Double>,
        _ range: ClosedRange<Double> = 0...100, unit: String = "%"
    ) -> some View {
        StudioSlider(
            label: title, value: $editor.adjustments.development.printSettings[dynamicMember: key],
            range: range, reset: defaults[keyPath: key], unit: unit, editor: editor)
    }
}
