import SwiftUI

struct Welcome: View {
    let dropping: Bool
    let choose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var appearance

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().frame(width: 132, height: 132)
                .shadow(color: .indigo.opacity(0.18), radius: 16, y: 8)
                .scaleEffect(dropping && !reduceMotion ? 1.08 : 1)
                .animation(.snappy(duration: 0.22), value: dropping)
                .accessibilityHidden(true)
            Text("Focale").font(.system(size: 36, weight: .bold)).padding(.top, 12)
            Text(
                dropping
                    ? "Release to open your photos"
                    : "Drop photos here to adjust focus, color, and resolution."
            )
            .font(.system(size: 16)).foregroundStyle(.secondary).padding(.top, 8)
            Button(action: choose) {
                Label("Choose Photos…", systemImage: "photo.on.rectangle")
                    .fontWeight(.medium).padding(.horizontal, 12).padding(.vertical, 3)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
            .controlSize(.large).padding(.top, 25).keyboardShortcut(.defaultAction)
            Text("HEIC, JPEG, PNG, TIFF").foregroundStyle(.secondary)
                .font(.callout).padding(.top, 12)
            Spacer()
            Label("Processed on this Mac", systemImage: "lock")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                RadialGradient(
                    colors: [.cyan.opacity(0.14), .clear], center: .init(x: 0.35, y: 0.3),
                    startRadius: 4, endRadius: 385)
                RadialGradient(
                    colors: [.indigo.opacity(appearance == .dark ? 0.22 : 0.11), .clear],
                    center: .init(x: 0.67, y: 0.45), startRadius: 5, endRadius: 390)
            }.ignoresSafeArea()
        }
    }
}
