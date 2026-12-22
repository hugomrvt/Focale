import AppKit
import Darwin
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

extension Editor {
    func importPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, busy == nil, recipePreview == nil else { return }
        let panel = NSOpenPanel()
        panel.title = "Import from Photos"
        panel.message =
            "Choose where to keep a new “Focale Photos” folder. Projects use these copies. A synced folder may upload them."
        panel.prompt = "Import"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let selection = PhotosImport(count: items.count) { index in
            try await items[index].loadTransferable(type: Data.self)
        }
        importPhotos(selection, into: folder)
    }
}

struct PhotosImport: Sendable {
    let count: Int
    let read: @Sendable (Int) async throws -> Data?

    private struct Unavailable: LocalizedError {
        let number: Int
        var errorDescription: String? {
            "Photo \(number) couldn’t be read. Check that it’s available in Photos or select a different image."
        }
    }

    // Keep each encoded image intact, including orientation and any depth data supplied by Photos.
    private static func fileExtension(_ data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
            let identifier = CGImageSourceGetType(source), let type = UTType(identifier as String),
            type.conforms(to: .image)
        else { return nil }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 64,
        ]
        guard CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) != nil,
            CGImageSourceGetStatusAtIndex(source, index) == .statusComplete
        else { return nil }
        return type.preferredFilenameExtension
    }

    @PhotoProcessing
    func save(in folder: URL, progress: @MainActor @Sendable (Int) -> Void) async throws -> [URL] {
        guard count > 0, folder.isFileURL else { throw CocoaError(.fileWriteInvalidFileName) }
        try Task.checkCancellation()
        let manager = FileManager.default
        let staging = folder.appendingPathComponent(".focale-\(UUID())", isDirectory: true)
        try manager.createDirectory(
            at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: staging) }
        var names: [String] = []
        // Request one photo at a time so memory use doesn't grow with the number selected.
        for index in 0..<count {
            try Task.checkCancellation()
            await progress(index + 1)
            try Task.checkCancellation()
            let data = try await read(index)
            try Task.checkCancellation()
            guard let data, let ext = autoreleasepool(invoking: { Self.fileExtension(data) }) else {
                throw Unavailable(number: index + 1)
            }
            let name = "Photo \(index + 1).\(ext)"
            try data.write(to: staging.appendingPathComponent(name), options: .withoutOverwriting)
            names.append(name)
        }
        // Publish the whole selection at once, even when two imports choose the same location.
        var number = 1
        while true {
            try Task.checkCancellation()
            let name = number == 1 ? "Focale Photos" : "Focale Photos \(number)"
            let target = folder.appendingPathComponent(name, isDirectory: true)
            if renamex_np(staging.path, target.path, UInt32(RENAME_EXCL)) == 0 {
                return names.map { target.appendingPathComponent($0) }
            }
            guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            number += 1
        }
    }
}
