import SwiftUI
import UniformTypeIdentifiers

extension Color {
    // Parallax orange and the deeper red of its second lens, for contrast on light backgrounds.
    #if os(macOS)
        static let focaleAccent = Color(
            nsColor: NSColor(name: nil) { appearance in
                if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
                    return NSColor(srgbRed: 1, green: 134 / 255, blue: 40 / 255, alpha: 1)
                }
                return NSColor(srgbRed: 212 / 255, green: 28 / 255, blue: 38 / 255, alpha: 1)
            })
        static let focaleActionText = Color(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .black : .white
            })
    #else
        static let focaleAccent = Color(red: 1, green: 134 / 255, blue: 40 / 255)
        static let focaleActionText = Color.black
    #endif
}

// Inactive windows dim the native prominent fill independently of custom label colors.
#if os(macOS)
    struct SourceActionStyle: ButtonStyle {
        @Environment(\.isEnabled) private var enabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.fontWeight(.medium)
                .padding(.horizontal, 15).padding(.vertical, 6)
                .foregroundStyle(Color.focaleActionText)
                .background(Color.focaleAccent, in: Capsule())
                .contentShape(Capsule())
                .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.55)
        }
    }
#endif

/// The user chooses each folder. Never scan a provider root or infer an account from its path.
struct DriveShortcut: Codable, Sendable {
    static let providers = ["iCloud Drive", "Dropbox", "Box", "Google Drive", "OneDrive"]
    let name: String
    private let bookmark: Data

    init(folder: URL) throws {
        guard folder.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        guard try folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        name = folder.lastPathComponent
        bookmark = try folder.bookmarkData(
            options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func resolve() throws -> URL {
        var stale = false
        let folder = try URL(
            resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil,
            bookmarkDataIsStale: &stale)
        guard folder.isFileURL, !stale else { throw CocoaError(.fileReadNoSuchFile) }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        guard try folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return folder
    }
}

struct CloudLocationsView: View {
    let onBrowse: ([URL]) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("Focale.cloudShortcuts") private var data = Data()
    @State private var pinning = false
    @State private var provider = ""
    @State private var browsing = false
    @State private var directory: URL?
    @State private var scoped = false
    @State private var error: String?
    @State private var folderTask: Task<Void, Never>?

    private var shortcuts: [String: DriveShortcut] {
        (try? PropertyListDecoder().decode([String: DriveShortcut].self, from: data)) ?? [:]
    }

    #if os(macOS)
        private let multiple = true
        private let guidance =
            "Select a location in the Finder sidebar. For other drives, install the provider’s Mac app and sign in."
    #else
        private let multiple = false
        private let guidance =
            "In Files, tap Browse to see Locations. To add a drive, sign in to its app, then choose More → Edit in Browse."
    #endif

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Cloud Drives", systemImage: "icloud")
                            .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(guidance).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        let pins = shortcuts
                        VStack(spacing: 0) {
                            ForEach(DriveShortcut.providers, id: \.self) { name in
                                if name != DriveShortcut.providers.first { Divider() }
                                row(name, pin: pins[name])
                            }
                        }
                        .disabled(folderTask != nil)
                        .padding(.horizontal, 14)
                        .background(.quaternary.opacity(0.55), in: .rect(cornerRadius: 14))
                        Text(
                            "Pin a folder for quick access on this device. Removing a shortcut leaves your files in place."
                        )
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(22)
                    .fileImporter(isPresented: $pinning, allowedContentTypes: [.folder]) { result in
                        do {
                            let folder = try result.get()
                            folderTask = Task {
                                defer { folderTask = nil }
                                do {
                                    let pin = try await Task.detached { try DriveShortcut(folder: folder) }.value
                                    if !Task.isCancelled { save(pin, for: provider) }
                                } catch {
                                    if !Task.isCancelled {
                                        self.error = "Couldn’t pin this folder. Check drive access and try again."
                                    }
                                }
                            }
                        } catch {
                            self.error = "Couldn’t pin this folder. Choose a folder available in Files or Finder."
                        }
                    }
                    .fileDialogMessage("Choose the \(provider) folder to pin in Focale.")
                }
                Divider()
                HStack {
                    Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    Spacer()
                    if folderTask != nil { ProgressView().controlSize(.small) }
                    Button("Browse Files…") { browsing = true }
                        #if os(macOS)
                            .buttonStyle(SourceActionStyle())
                        #else
                            .buttonStyle(.borderedProminent).foregroundStyle(Color.focaleActionText)
                        #endif
                        .keyboardShortcut(.defaultAction)
                        .disabled(folderTask != nil)
                        .accessibilityIdentifier("cloud.browse")
                }
                .controlSize(.large).padding(18)
            }
            #if os(iOS)
                .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        #if os(macOS)
            .frame(width: 440, height: 500)
        #endif
        .tint(.focaleAccent)
        .fileImporter(isPresented: $browsing, allowedContentTypes: [.image], allowsMultipleSelection: multiple) {
            result in
            defer { releaseFolder() }
            do {
                let urls = try result.get()
                guard !urls.isEmpty else { return }
                onBrowse(urls)
                dismiss()
            } catch {
                self.error = "Couldn’t open this selection. Check the drive connection or try a downloaded copy."
            }
        } onCancellation: {
            releaseFolder()
        }
        .fileDialogDefaultDirectory(directory)
        .onDisappear { folderTask?.cancel() }
        .alert("Cloud Drives", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: {
            Text(error ?? "")
        }
    }

    private func row(_ name: String, pin: DriveShortcut?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: pin == nil ? "folder" : "folder.fill").foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).fontWeight(.medium)
                if let pin {
                    Text(verbatim: pin.name).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(.secondary).font(.caption)
                }
            }
            Spacer(minLength: 0)
            if let pin {
                Button("Open…") { browse(pin) }
                    .accessibilityLabel("Open photos from \(name)")
                Menu {
                    Button("Change Folder…") { chooseFolder(name) }
                    Button("Remove Shortcut", systemImage: "pin.slash") { save(nil, for: name) }
                } label: {
                    Label("Manage \(name)", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton).fixedSize()
            } else {
                Button("Pin Folder…") { chooseFolder(name) }
                    .accessibilityLabel("Pin \(name) folder")
                    .accessibilityIdentifier("cloud.pin.\(name)")
            }
        }
        .buttonStyle(.borderless)
        .frame(minHeight: 46)
        .padding(.vertical, 1)
    }

    private func chooseFolder(_ name: String) {
        provider = name
        pinning = true
    }

    private func save(_ shortcut: DriveShortcut?, for name: String) {
        var pins = shortcuts
        pins[name] = shortcut
        do {
            data = try PropertyListEncoder().encode(pins)
        } catch {
            self.error = "Couldn’t save this shortcut. Try again."
        }
    }

    private func browse(_ pin: DriveShortcut) {
        folderTask = Task {
            defer { folderTask = nil }
            do {
                let folder = try await Task.detached { try pin.resolve() }.value
                guard !Task.isCancelled else { return }
                directory = folder
                scoped = folder.startAccessingSecurityScopedResource()
                browsing = true
            } catch {
                if !Task.isCancelled {
                    self.error = "The pinned folder is unavailable. Reconnect your drive or choose Change Folder."
                }
            }
        }
    }

    private func releaseFolder() {
        if scoped { directory?.stopAccessingSecurityScopedResource() }
        directory = nil
        scoped = false
    }
}
