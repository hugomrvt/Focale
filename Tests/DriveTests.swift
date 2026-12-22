import Foundation

func testDriveShortcuts(folder: URL, image: URL) throws {
    let names = DriveShortcut.providers
    precondition(names == ["iCloud Drive", "Dropbox", "Box", "Google Drive", "OneDrive"])
    let pin = try DriveShortcut(folder: folder)
    let data = try PropertyListEncoder().encode([names[0]: pin])
    let restored = try PropertyListDecoder().decode([String: DriveShortcut].self, from: data)
    let location = try restored[names[0]]?.resolve()
    precondition(location?.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path)
    precondition(pin.name == folder.lastPathComponent)
    precondition((try? DriveShortcut(folder: image)) == nil)
    precondition((try? DriveShortcut(folder: URL(string: "https://example.com/")!)) == nil)
    let disposable = folder.appendingPathComponent("Missing", isDirectory: true)
    try FileManager.default.createDirectory(at: disposable, withIntermediateDirectories: false)
    let offline = try DriveShortcut(folder: disposable)
    try FileManager.default.removeItem(at: disposable)
    precondition((try? offline.resolve()) == nil)
    print("OK • Drive shortcuts persist local folder selections and reject unavailable or invalid locations")
}
