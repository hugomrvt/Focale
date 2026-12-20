import SwiftUI

/// Moving the loupe reuses the full export image to avoid running inference again.
struct DetailLoupe: View {
    let engine: PortraitEngine
    let settings: Adjustments
    let options: ExportOptions
    let preview: CGImage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var scale
    @State private var point = CGPoint(x: 0.5, y: 0.5)
    @State private var inspection: PortraitEngine.Inspection?
    @State private var crops: (CGImage, CGImage, Bool)?
    @State private var failure: String?
    private let side: CGFloat = 294

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label("100% Loupe", systemImage: "plus.magnifyingglass").font(.title2.bold())
                Spacer()
                if let size = try? options.target(for: settings.framing.size(for: engine.size)) {
                    Text("\(Int(size.width)) × \(Int(size.height)) px").monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Group {
                if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else if let crops {
                    HStack(spacing: 12) {
                        detail(crops.0, title: crops.2 ? "Faithful" : "Cropped Original")
                        detail(crops.1, title: crops.2 ? "On-Device AI" : "Edited")
                    }
                } else {
                    ProgressView("Preparing details…")
                }
            }.frame(width: 2 * side + 12, height: side + 30)
            HStack(spacing: 16) {
                if failure == nil {
                    navigator
                    Text(
                        "Click or drag on the thumbnail to move the loupe. Each image pixel maps to one screen pixel."
                    )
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
        .task(id: Selection(point: point, ready: inspection != nil, scale: scale)) {
            guard let inspection else { return }
            do {
                let length = (side * scale).rounded()
                let result = try await inspection.detail(at: point, pixels: CGSize(width: length, height: length))
                try Task.checkCancellation()
                crops = result
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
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
        return Image(decorative: preview, scale: 1).resizable()
            .frame(width: width, height: height)
            .overlay {
                Image(systemName: "plus.circle").foregroundStyle(.white).shadow(radius: 1)
                    .position(x: point.x * width, y: point.y * height)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .gesture(
                DragGesture(minimumDistance: 0).onChanged {
                    point = CGPoint(x: min(1, max(0, $0.location.x / width)), y: min(1, max(0, $0.location.y / height)))
                }
            )
            .accessibilityLabel("Detail area")
            .accessibilityAdjustableAction { direction in
                point.x = min(1, max(0, point.x + (direction == .increment ? 0.1 : -0.1)))
            }
    }
}
