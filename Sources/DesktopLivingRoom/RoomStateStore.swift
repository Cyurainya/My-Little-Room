import Foundation

struct RoomStateStore {
    let directory: URL
    var fileURL: URL { directory.appendingPathComponent("room-items.json") }

    init(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/DesktopLivingRoom", isDirectory: true)) {
        self.directory = directory
    }

    func load() throws -> [DisplayItem] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        return try JSONDecoder().decode([DisplayItem].self, from: Data(contentsOf: fileURL))
    }

    func save(_ items: [DisplayItem]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: fileURL, options: .atomic)
    }
}
