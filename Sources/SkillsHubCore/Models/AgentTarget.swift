import Foundation

/// Represents one of the supported global AI coding agents and its flat skills directory.
public struct AgentTarget: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let displayName: String
    public let shortLabel: String
    public let skillsDirectoryURL: URL
    public let ignoredEntryNames: Set<String>
    public let isCustom: Bool

    public init(
        id: String,
        displayName: String,
        shortLabel: String,
        skillsDirectoryURL: URL,
        ignoredEntryNames: Set<String> = [],
        isCustom: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.shortLabel = shortLabel
        self.skillsDirectoryURL = skillsDirectoryURL
        self.ignoredEntryNames = ignoredEntryNames
        self.isCustom = isCustom
    }

    /// Default global agent targets derived from the current user's home directory.
    public static func defaultTargets(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [AgentTarget] {
        [
            AgentTarget(
                id: "claude",
                displayName: "Claude Code",
                shortLabel: "C",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".claude/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "codex",
                displayName: "Codex",
                shortLabel: "X",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".codex/skills", isDirectory: true),
                ignoredEntryNames: [".system"]
            ),
            AgentTarget(
                id: "pi",
                displayName: "Pi Agent",
                shortLabel: "P",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".pi/agent/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "agents",
                displayName: "Antigravity",
                shortLabel: "A",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".agents/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "opencode",
                displayName: "OpenCode",
                shortLabel: "OC",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".config/opencode/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "gemini",
                displayName: "Gemini CLI",
                shortLabel: "G",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".gemini/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "copilot",
                displayName: "GitHub Copilot",
                shortLabel: "CP",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".copilot/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "workbuddy",
                displayName: "WorkBuddy",
                shortLabel: "WB",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".workbuddy/skills", isDirectory: true)
            ),
            AgentTarget(
                id: "qoder",
                displayName: "Qoder",
                shortLabel: "Q",
                skillsDirectoryURL: homeDirectory.appendingPathComponent(".qoder/skills", isDirectory: true)
            )
        ]
    }
}
