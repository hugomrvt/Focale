import SwiftUI

struct PrintInspector: View {
    @ObservedObject var editor: Editor
    @State private var materials = false
    @State private var light = false
    private var current: PrintSettings { editor.adjustments.development.printSettings }
    private var active: Bool { editor.adjustments.development.printing != nil }
    private var defaults: PrintSettings { current.look?.settings ?? PrintSettings() }
    private var comparing: Bool { editor.mode == .split && editor.comparison == .noPrint }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                HStack {
                    Text(current.look?.name ?? (active ? "Custom" : "No Print")).font(.headline)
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
                    Button("Remove") { editor.adjustments.development.printing = nil }
                        .buttonStyle(.link).controlSize(.small)
                        .help("Remove only the print, textures, and frame")
                }
                control("Print Intensity", \.intensity)
            }.disabled(!active)
            HStack {
                Label("Frame", systemImage: "rectangle.inset.filled")
                Spacer()
                Picker("Frame", selection: $editor.adjustments.development.printSettings.frame) {
                    ForEach(PrintFrame.allCases, id: \.self) { Text($0.name).tag($0) }
                }.labelsHidden().frame(width: 149)
            }
            if current.frame != .none {
                control("Frame Width", \.width)
            }
            DisclosureGroup(isExpanded: $materials) {
                VStack(spacing: 10) {
                    control("Print Grain", \.grain)
                    control("Paper", \.paper)
                    control("Dust", \.dust)
                    control("Scratches", \.scratches)
                    Button {
                        editor.adjustments.development.printSettings.seed = (current.seed &+ 1) & 0x7fff
                    } label: {
                        Label("Shuffle Pattern", systemImage: "shuffle")
                    }
                    .disabled(current.paper + current.dust + current.scratches == 0)
                    .help("Move fibers, dust, and scratches without changing their intensity")
                }.padding(.top, 8)
            } label: {
                Label("Grain and Textures", systemImage: "circle.hexagongrid")
            }
            DisclosureGroup(isExpanded: $light) {
                VStack(spacing: 10) {
                    if current.look != nil { control("Print Color", \.color) }
                    control("Bloom", \.bloom)
                    control("Halation", \.halation)
                    control("Motion Blur", \.motion)
                    if current.motion > 0 { control("Angle", \.angle, -90...90, unit: "°") }
                }.padding(.top, 8)
            } label: {
                Label("Tone and Motion", systemImage: "light.max")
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
