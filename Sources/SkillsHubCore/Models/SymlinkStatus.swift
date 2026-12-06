import Foundation

/// Describes the filesystem link state of a skill inside an agent's skills directory.
public enum SymlinkStatus: Equatable, Hashable, Sendable {
    /// Target exists as a symlink pointing directly to the expected source skill directory.
    case linked
    /// Target exists as a symlink pointing to a different directory (e.g. another group's variant).
    case linkedElsewhere(destinationPath: String)
    /// Target exists as a real directory or regular file, not a symlink.
    case conflictEntity
    /// Target does not exist in the agent's skills directory.
    case notLinked

    public var isLinkedToSource: Bool {
        if case .linked = self { return true }
        return false
    }

    public var hasWarning: Bool {
        switch self {
        case .linkedElsewhere, .conflictEntity:
            return true
        case .linked, .notLinked:
            return false
        }
    }

    public var statusText: String {
        switch self {
        case .linked:
            return "已启用"
        case .linkedElsewhere(let destinationPath):
            return "指向其他源: \(destinationPath)"
        case .conflictEntity:
            return "实体目录冲突"
        case .notLinked:
            return "未启用"
        }
    }
}
