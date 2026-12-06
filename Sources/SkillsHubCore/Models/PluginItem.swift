import Foundation

public enum PluginProvider: String, CaseIterable, Identifiable, Hashable, Sendable {
    case codex
    case claude

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex:
            return "Codex"
        case .claude:
            return "Claude Code"
        }
    }
}

/// Represents a built-in/official plugin entry configured in Codex or Claude Code.
public struct PluginItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let provider: PluginProvider
    public let pluginKey: String
    public let displayName: String
    public let marketplace: String?
    public var isEnabled: Bool
    public let configURL: URL

    public init(
        provider: PluginProvider,
        pluginKey: String,
        isEnabled: Bool,
        configURL: URL
    ) {
        self.id = "\(provider.rawValue):\(pluginKey)"
        self.provider = provider
        self.pluginKey = pluginKey
        let parts = pluginKey.split(separator: "@", maxSplits: 1).map(String.init)
        self.displayName = parts.first ?? pluginKey
        self.marketplace = parts.count > 1 ? parts[1] : nil
        self.isEnabled = isEnabled
        self.configURL = configURL
    }
}
