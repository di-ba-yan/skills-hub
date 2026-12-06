import Foundation

/// Stores lightweight user preferences (such as custom skills root path) without caching symlink states.
public final class AppSettingsStore: @unchecked Sendable {
    private let userDefaults: UserDefaults
    private let homeDirectory: URL
    private static let skillsRootKey = "skillsHub.skillsRootPath"

    public init(
        userDefaults: UserDefaults = .standard,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.userDefaults = userDefaults
        self.homeDirectory = homeDirectory
    }

    public var defaultSkillsRootURL: URL {
        homeDirectory.appendingPathComponent(".my-skills", isDirectory: true).standardizedFileURL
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
}
