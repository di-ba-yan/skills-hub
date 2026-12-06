import Foundation

/// Represents a user-registered local project directory for project-level skill mounting.
public struct ProjectItem: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let path: String

    public var url: URL {
        URL(fileURLWithPath: path, isDirectory: true)
    }

    public var agentsSkillsURL: URL {
        url.appendingPathComponent(".agents/skills", isDirectory: true)
    }

    public var claudeSkillsURL: URL {
        url.appendingPathComponent(".claude/skills", isDirectory: false)
    }

    public var gitExcludeURL: URL {
        url.appendingPathComponent(".git/info/exclude", isDirectory: false)
    }

    public var hasGitRepository: Bool {
        FileManager.default.fileExists(atPath: url.appendingPathComponent(".git", isDirectory: true).path)
    }

    public init(url: URL) {
        let standardized = url.standardizedFileURL
        self.id = standardized.path
        self.name = standardized.lastPathComponent
        self.path = standardized.path
    }
}
