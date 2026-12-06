import Foundation

/// Auxiliary file or directory alongside `SKILL.md` (e.g. `references/`, `scripts/`).
public struct AuxiliaryEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let isDirectory: Bool

    public init(name: String, url: URL, isDirectory: Bool) {
        self.id = url.path
        self.name = name
        self.url = url
        self.isDirectory = isDirectory
    }
}

/// Represents a single skill discovered under the unified `~/my-skills/<group>/<skill>/` source tree.
public struct SkillItem: Identifiable, Hashable, Sendable {
    /// Unique identifier (`<group>/<directoryName>`).
    public let id: String
    public let group: String
    public let directoryName: String
    public let name: String
    public let description: String
    public let sourceURL: URL
    public let skillMarkdownURL: URL
    public let markdownContent: String
    public let auxiliaryEntries: [AuxiliaryEntry]

    public init(
        group: String,
        directoryName: String,
        name: String,
        description: String,
        sourceURL: URL,
        skillMarkdownURL: URL,
        markdownContent: String,
        auxiliaryEntries: [AuxiliaryEntry]
    ) {
        self.id = "\(group)/\(directoryName)"
        self.group = group
        self.directoryName = directoryName
        self.name = name
        self.description = description
        self.sourceURL = sourceURL
        self.skillMarkdownURL = skillMarkdownURL
        self.markdownContent = markdownContent
        self.auxiliaryEntries = auxiliaryEntries
    }
}
