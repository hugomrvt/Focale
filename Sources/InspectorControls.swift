import SwiftUI

// A disclosure owns the whole row. Its optional reset stays outside the toggle's hit area.
struct InspectorDisclosure<Content: View>: View {
    let title: String
    let symbol: String
    @Binding var isExpanded: Bool
    var summary: String? = nil
    var reset: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: symbol).frame(width: 17).foregroundStyle(.secondary)
                    Text(title).font(.headline).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 2)
                    if reset != nil { Color.clear.frame(width: 42, height: 1) }
                    if let summary, !isExpanded {
                        Text(summary).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 12)
                }
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(
                [
                    reset != nil ? "Modified" : nil, isExpanded ? nil : summary,
                    isExpanded ? "Expanded" : "Collapsed",
                ].compactMap { $0 }.joined(separator: ", ")
            )
            .accessibilityHint(isExpanded ? "Hide controls" : "Show controls")
            .overlay(alignment: .trailing) {
                if let reset {
                    Button("Reset", action: reset)
                        .buttonStyle(.borderless).controlSize(.small)
                        .padding(.trailing, 22)
                        .accessibilityLabel("Reset \(title)")
                        .help("Reset \(title) only")
                }
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 16, content: content)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// SwiftUI's macOS segmented picker hugs the longest label. Keep the same edges across tools.
struct InspectorSegments<Value: Equatable>: NSViewRepresentable {
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]

    @MainActor final class Coordinator: NSObject {
        var control: InspectorSegments
        init(_ control: InspectorSegments) { self.control = control }

        @objc func select(_ sender: NSSegmentedControl) {
            guard control.options.indices.contains(sender.selectedSegment) else { return }
            control.selection = control.options[sender.selectedSegment].0
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: options.map(\.1), trackingMode: .selectOne,
            target: context.coordinator, action: #selector(Coordinator.select(_:)))
        control.segmentDistribution = .fillEqually
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.control = self
        control.setAccessibilityLabel(title)
        if control.segmentCount != options.count { control.segmentCount = options.count }
        for (index, option) in options.enumerated() where control.label(forSegment: index) != option.1 {
            control.setLabel(option.1, forSegment: index)
        }
        control.selectedSegment = options.firstIndex { $0.0 == selection } ?? -1
        control.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        let size = nsView.intrinsicContentSize
        guard let width = proposal.width, width.isFinite else { return size }
        return CGSize(width: width, height: size.height)
    }
}
