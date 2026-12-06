import Foundation

/// Persists the list of user-added local projects in Application Support JSON.
public final class ProjectStore: @unchecked Sendable {
    public let storageURL: URL

    public init(storageURL: URL? = nil) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.storageURL = appSupport
                .appendingPathComponent("SkillsHub", isDirectory: true)
                .appendingPathComponent("projects.json", isDirectory: false)
        }
    }

    public func load() -> [ProjectItem] {
        guard let data = try? Data(contentsOf: storageURL),
              let items = try? JSONDecoder().decode([ProjectItem].self, from: data) else {
            return []
        }
        return items
    }

    public func save(_ projects: [ProjectItem]) throws {
        let directory = storageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(projects)
        try data.write(to: storageURL, options: [.atomic])
    }
}
