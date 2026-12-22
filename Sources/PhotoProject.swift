import CryptoKit
import Foundation
import UniformTypeIdentifiers

extension UTType {
    static let focaleProject = UTType(exportedAs: "com.hugomrvt.focale.project", conformingTo: .json)
}

struct PhotoProject: Codable, Sendable {
    enum Issue: String, LocalizedError {
        case format = "The project is incomplete or contains unsupported settings."
        case version = "This project needs a different version of Focale."
        case source = "Choose the unchanged original photo for this project."
        case large = "This project exceeds the 16 MB limit."
        case subject = "Focale couldn’t recover the selected subject in this photo."
        var errorDescription: String? { rawValue }
    }

    private static let byteLimit = 16 * 1024 * 1024
    private let schemaVersion: Int
    private let engineVersion: String
    let originalName: String
    let originalSHA256: Data
    let adjustments: Adjustments
    let options: ExportOptions

    init(source: URL, digest: Data, adjustments: Adjustments, options: ExportOptions) {
        schemaVersion = 1
        engineVersion = "1.2.0"
        originalName = source.lastPathComponent
        originalSHA256 = digest
        // Vision instance IDs belong to one observation. Re-select by the recorded point.
        var settings = adjustments
        settings.subjectID = nil
        self.adjustments = settings
        self.options = options
    }

    static func fingerprint(_ url: URL) throws -> Data {
        guard url.isFileURL, try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw Issue.source
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        return Data(hash.finalize())
    }

    func original(beside project: URL, selected: URL?) throws -> URL? {
        if let selected {
            guard try Self.fingerprint(selected.resolvingSymlinksInPath()) == originalSHA256 else { throw Issue.source }
            return selected
        }
        // Never follow a project-provided path, alias or link, or search a remote volume.
        let folder = project.deletingLastPathComponent()
        guard (try? folder.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true else { return nil }
        let candidate = folder.appendingPathComponent(originalName, isDirectory: false)
        guard
            let values = try? candidate.resourceValues(forKeys: [
                .isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey, .isUbiquitousItemKey, .contentTypeKey,
            ]), values.isRegularFile == true, values.isSymbolicLink == false, values.isAliasFile != true,
            values.isUbiquitousItem != true, values.contentType?.conforms(to: .image) == true,
            (try? Self.fingerprint(candidate)) == originalSHA256
        else { return nil }
        return candidate
    }

    static func read(from url: URL) throws -> Self {
        guard url.isFileURL else { throw Issue.format }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw Issue.format }
        if let size = values.fileSize, size > byteLimit { throw Issue.large }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: byteLimit + 1) ?? Data()
        guard data.count <= byteLimit else { throw Issue.large }
        guard let project = try? JSONDecoder().decode(Self.self, from: data) else { throw Issue.format }
        try project.validate()
        return project
    }

    func write(to url: URL) throws {
        guard url.isFileURL, url.pathExtension.lowercased() == "focale" else { throw Issue.format }
        try validate()
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.byteLimit else { throw Issue.large }
        try data.write(to: url, options: .atomic)
    }

    private func validate() throws {
        guard schemaVersion == 1, engineVersion == "1.2.0" || (engineVersion == "1.1.2" && adjustments.development.filter == nil) else { throw Issue.version }
        guard !originalName.isEmpty, originalName != ".", originalName != "..",
            !originalName.contains("/"), !originalName.contains("\0"), originalName.utf8.count <= 1024,
            originalSHA256.count == 32
        else { throw Issue.format }
        try PortableRecipe.validate(adjustments)
        func valid(_ p: CGPoint) -> Bool { (0...1).contains(p.x) && (0...1).contains(p.y) }
        let a = adjustments
        let crop = a.framing
        guard valid(a.center), a.focusPoint.map(valid) ?? true, a.subjectID == nil,
            (5...90).contains(a.radius), (0...20).contains(a.softness), (-15...15).contains(a.edge),
            (0...75).contains(a.foreground), (0...3).contains(crop.turns), (-15...15).contains(crop.straighten),
            (10...100).contains(crop.width), (10...100).contains(crop.height), (100...300).contains(crop.zoom),
            (-100...100).contains(crop.x), (-100...100).contains(crop.y),
            (1...100).contains(options.quality), (0...100).contains(options.sharpness),
            (1...16384).contains(options.longEdge), a.strokes.count <= 10_000
        else { throw Issue.format }
        var points = 0
        for stroke in a.strokes {
            points += stroke.points.count
            guard (0.01...0.25).contains(stroke.diameter), !stroke.points.isEmpty,
                points <= 300_000, stroke.points.allSatisfy(valid)
            else { throw Issue.format }
        }
    }
}
