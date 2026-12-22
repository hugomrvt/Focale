import SwiftUI

struct Welcome: View {
    // The Dock can tint the system icon. Keep the original filters in the editor.
    private static let icon: NSImage =
        Bundle.main.url(forResource: "Focale", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) } ?? NSApplication.shared.applicationIconImage

    let dropping: Bool
    let opening: Bool
    let choose: () -> Void
    let library: () -> Void
    let cloud: () -> Void
    let openProject: () -> Void
    @AppStorage("Focale.didWelcome") private var didWelcome = false
    @State private var settled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var appearance

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Group {
                if didWelcome || dropping || opening || reduceMotion {
                    Image(nsImage: Self.icon).renderingMode(.original).resizable()
                } else {
                    ParallaxMark(spread: settled ? 0 : 8)
                }
            }
            .frame(width: 132, height: 132)
            .shadow(color: .black.opacity(0.10), radius: 16, y: 8)
            .scaleEffect(dropping && !reduceMotion ? 1.08 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: dropping)
            .accessibilityHidden(true)
            .task(id: dropping || opening || reduceMotion) {
                guard !didWelcome else { return }
                if !dropping && !opening && !reduceMotion {
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.22)) { settled = true }
                    try? await Task.sleep(for: .milliseconds(220))
                }
                didWelcome = true
            }
            Text("Focale").font(.custom("Georgia", fixedSize: 36)).tracking(-1.6).padding(.top, 12)
            Text(
                dropping
                    ? "Release to open photos or a project"
                    : "A private creative darkroom for your photos."
            )
            .font(.system(size: 16)).foregroundStyle(.secondary).padding(.top, 8)
            HStack(spacing: 10) {
                Button(action: library) {
                    Label("Import from Photos…", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(SourceActionStyle())
                .keyboardShortcut(.defaultAction)
                .help("Choose photos from your Apple Photos library (⌥⌘O)")
                .accessibilityIdentifier("open.library")
                Button("Open Files…", systemImage: "folder", action: choose)
                    .help("Open photos in Finder (⌘O)")
                    .accessibilityIdentifier("open.files")
                Button("Cloud Drives…", systemImage: "icloud", action: cloud)
                    .help("Open a photo or pin a folder in iCloud Drive, Dropbox, Box, Google Drive or OneDrive")
                    .accessibilityIdentifier("open.cloud")
            }
            .fontWeight(.medium).controlSize(.large).buttonBorderShape(.capsule)
            .padding(.top, 25)
            Button("Open Project…", action: openProject)
                .buttonStyle(.plain).foregroundStyle(Color.focaleAccent).padding(.top, 14)
            Text("Drop a photo or .focale project here.").foregroundStyle(.secondary)
                .font(.callout).padding(.top, 10)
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
                    colors: [Color(red: 1, green: 134 / 255, blue: 40 / 255).opacity(0.13), .clear],
                    center: .init(x: 0.35, y: 0.3),
                    startRadius: 4, endRadius: 385)
                RadialGradient(
                    colors: [Color(red: 212 / 255, green: 28 / 255, blue: 38 / 255)
                        .opacity(appearance == .dark ? 0.15 : 0.07), .clear],
                    center: .init(x: 0.67, y: 0.45), startRadius: 5, endRadius: 390)
            }.ignoresSafeArea()
        }
    }
}

// Match the three multiply layers in Resources/Focale.svg at the welcome icon's display size.
private struct ParallaxMark: View {
    let spread: CGFloat

    private func gradient(_ colors: [UInt32]) -> LinearGradient {
        LinearGradient(
            colors: colors.map { value in
                Color(
                    red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255,
                    blue: Double(value & 255) / 255)
            }, startPoint: .topLeading, endPoint: .init(x: 0.25, y: 1))
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .fill(gradient([0xfffef9, 0xe9e6df]))
                .frame(width: 106, height: 106)
                .shadow(color: .black.opacity(0.14), radius: 2, y: 2)
            ZStack {
                Ellipse().fill(gradient([0xffca65, 0xff7626, 0xfb360e]))
                    .offset(x: -17.3 - spread).blendMode(.multiply)
                Ellipse().fill(gradient([0xff8628, 0xf53617, 0xd41c26])).blendMode(.multiply)
                Ellipse().fill(gradient([0xff4a1f, 0xd21320, 0x670b31]))
                    .offset(x: 17.3 + spread).blendMode(.multiply)
            }
            .frame(width: 39, height: 70).rotationEffect(.degrees(26))
        }
        .compositingGroup()
    }
}
