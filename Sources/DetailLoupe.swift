import Accessibility
import SwiftUI

/// Moving the loupe reuses the full export image to avoid running inference again.
struct DetailLoupe: View {
    let engine: PortraitEngine
    let settings: Adjustments
    let options: ExportOptions
    let preview: CGImage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityShowButtonShapes) private var showBorders
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var navigating: Bool
    @State private var point = CGPoint(x: 0.5, y: 0.5)
    @State private var inspection: PortraitEngine.Inspection?
    @State private var crops: (selection: Selection, pair: (CGImage, CGImage, Bool))?
    @State private var failure: String?
    private let side: CGFloat = 294

    var body: some View {
        let selection = Selection(point: point, ready: inspection != nil, scale: scale)
        VStack(spacing: 16) {
            HStack {
                Label("100% Loupe", systemImage: "plus.magnifyingglass").font(.title2.bold())
                Spacer()
                if let crops, crops.selection != selection, failure == nil {
                    Text("Updating…").foregroundStyle(.secondary)
                }
                if let size = try? options.target(for: settings.framing.size(for: engine.size)) {
                    Text("Output \(Int(size.width)) × \(Int(size.height)) px")
                        .monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
            }
            Group {
                if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else if let crops {
                    HStack(spacing: 12) {
                        detail(crops.pair.0, title: crops.pair.2 ? "Faithful" : "Cropped Original")
                        detail(crops.pair.1, title: crops.pair.2 ? "On-Device AI" : "Edited")
                    }
                } else {
                    ProgressView("Preparing details…")
                }
            }.frame(width: 2 * side + 12, height: side + 30)
            HStack(spacing: 16) {
                if failure == nil {
                    navigator
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Drag or use the arrow keys on the thumbnail. Each image pixel maps to one screen pixel.")
                        if options.jpeg { Text("Before JPEG compression").fontWeight(.medium) }
                    }
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 2 * side + 56)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            do {
                let ready = try await engine.inspect(settings, options: options)
                try Task.checkCancellation()
                inspection = ready
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
        .task(id: selection) {
            guard selection.ready, let inspection else { return }
            do {
                let length = (side * selection.scale).rounded()
                let result = try await inspection.detail(
                    at: selection.point, pixels: CGSize(width: length, height: length))
                try Task.checkCancellation()
                guard point == selection.point, scale == selection.scale else { return }
                crops = (selection, result)
            } catch {
                guard !Task.isCancelled, point == selection.point, scale == selection.scale else { return }
                failure = error.localizedDescription
            }
        }
    }

    private struct Selection: Equatable {
        let point: CGPoint
        let ready: Bool
        let scale: CGFloat
    }

    private func detail(_ image: CGImage, title: String) -> some View {
        VStack(spacing: 8) {
            Image(decorative: image, scale: scale).interpolation(.none)
                .frame(width: side, height: side)
                .background(Color(white: 0.09)).clipShape(RoundedRectangle(cornerRadius: 9))
            Text(title).font(.headline)
        }
    }

    private var navigator: some View {
        let ratio = min(144.0 / CGFloat(preview.width), 90.0 / CGFloat(preview.height))
        let width = CGFloat(preview.width) * ratio
        let height = CGFloat(preview.height) * ratio
        let targetWidth = max(28, width)
        let targetHeight = max(28, height)
        return Image(decorative: preview, scale: 1).resizable()
            .frame(width: width, height: height)
            .overlay {
                Image(systemName: "plus.circle.fill").symbolRenderingMode(.palette)
                    .foregroundStyle(.black, .white).shadow(radius: 1)
                    .position(x: point.x * width, y: point.y * height)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .frame(width: targetWidth, height: targetHeight)
            .overlay {
                if showBorders || contrast == .increased {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.primary, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    navigating = true
                    let x = (drag.location.x - (targetWidth - width) / 2) / width
                    let y = (drag.location.y - (targetHeight - height) / 2) / height
                    point = CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
                }
            )
            .focusable().focused($navigating)
            .onAppear { navigating = true }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                switch press.key {
                case .leftArrow: move(dx: -0.025)
                case .rightArrow: move(dx: 0.025)
                case .upArrow: move(dy: -0.025)
                case .downArrow: move(dy: 0.025)
                default: return .ignored
                }
                return .handled
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Detail area")
            .accessibilityValue(photoPosition(point))
            .accessibilityHint("Use arrow keys to move the loupe.")
            .accessibilityAdjustableAction { direction in
                move(dx: direction == .increment ? 0.1 : -0.1)
            }
            .accessibilityAction(named: "Move up") { move(dy: -0.1, announce: true) }
            .accessibilityAction(named: "Move down") { move(dy: 0.1, announce: true) }
    }

    private func move(dx: CGFloat = 0, dy: CGFloat = 0, announce: Bool = false) {
        point = CGPoint(x: min(1, max(0, point.x + dx)), y: min(1, max(0, point.y + dy)))
        if announce { AccessibilityNotification.Announcement(photoPosition(point)).post() }
    }
}
