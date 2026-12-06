import Foundation

/// Stores lightweight user preferences (such as custom skills root path and agent visibility) without caching symlink states.
public final class AppSettingsStore: @unchecked Sendable {
    private let userDefaults: UserDefaults
    private let homeDirectory: URL
    private static let skillsRootKey = "skillsHub.skillsRootPath"
    private static let disabledAgentIDsKey = "skillsHub.disabledAgentIDs"
    private static let customAgentsKey = "skillsHub.customAgents"

    public init(
        userDefaults: UserDefaults = .standard,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.userDefaults = userDefaults
        self.homeDirectory = homeDirectory
    }

    public var defaultSkillsRootURL: URL {
        homeDirectory.appendingPathComponent("skills", isDirectory: true).standardizedFileURL
    }

    public var skillsRootURL: URL {
        get {
            guard let savedPath = userDefaults.string(forKey: Self.skillsRootKey),
                  !savedPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return defaultSkillsRootURL
            }
            return URL(fileURLWithPath: savedPath, isDirectory: true).standardizedFileURL
        }
        set {
            userDefaults.set(newValue.standardizedFileURL.path, forKey: Self.skillsRootKey)
        }
    }

    public func resetSkillsRootToDefault() {
        userDefaults.removeObject(forKey: Self.skillsRootKey)
    }

    // MARK: - Agent Visibility & Custom Targets

    public var disabledAgentIDs: Set<String> {
        get {
            let stored = userDefaults.stringArray(forKey: Self.disabledAgentIDsKey) ?? []
            return Set(stored)
        }
        set {
            userDefaults.set(Array(newValue).sorted(), forKey: Self.disabledAgentIDsKey)
        }
    }

    public func isAgentEnabled(_ id: String) -> Bool {
        !disabledAgentIDs.contains(id)
    }

    public func setAgentEnabled(_ enabled: Bool, id: String) {
        var updated = disabledAgentIDs
        if enabled {
            updated.remove(id)
        } else {
            updated.insert(id)
        }
        disabledAgentIDs = updated
    }

    public var customAgents: [AgentTarget] {
        get {
            guard let data = userDefaults.data(forKey: Self.customAgentsKey),
                  let decoded = try? JSONDecoder().decode([AgentTarget].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            if let encoded = try? JSONEncoder().encode(newValue) {
                userDefaults.set(encoded, forKey: Self.customAgentsKey)
            }
        }
    }

    @discardableResult
    public func addCustomAgent(
        displayName: String,
        shortLabel: String,
        skillsDirectoryURL: URL,
        ignoredEntryNames: Set<String> = []
    ) -> AgentTarget {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLabel = String(shortLabel.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2))
        let target = AgentTarget(
            id: "custom-\(UUID().uuidString.lowercased())",
            displayName: trimmedName.isEmpty ? "Custom Agent" : trimmedName,
            shortLabel: trimmedLabel.isEmpty ? "CU" : trimmedLabel,
            skillsDirectoryURL: skillsDirectoryURL.standardizedFileURL,
            ignoredEntryNames: ignoredEntryNames,
            isCustom: true
        )
        var current = customAgents
        current.append(target)
        customAgents = current
        return target
    }

    public func removeCustomAgent(id: String) {
        customAgents = customAgents.filter { $0.id != id }
        var disabled = disabledAgentIDs
        disabled.remove(id)
        disabledAgentIDs = disabled
    }

    public func allAgentTargets(builtInTargets: [AgentTarget]? = nil) -> [AgentTarget] {
        let base = builtInTargets ?? AgentTarget.defaultTargets(homeDirectory: homeDirectory)
        return base + customAgents
    }

    public func enabledAgentTargets(builtInTargets: [AgentTarget]? = nil) -> [AgentTarget] {
        let disabled = disabledAgentIDs
        return allAgentTargets(builtInTargets: builtInTargets).filter { !disabled.contains($0.id) }
    }
}
