import Foundation

public enum PluginConfigError: LocalizedError, Equatable {
    case configFileNotFound(URL)
    case invalidConfigFormat(String)
    case pluginNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .configFileNotFound(let url):
            return "未找到插件配置文件：\(url.path)"
        case .invalidConfigFormat(let detail):
            return "插件配置文件格式异常：\(detail)"
        case .pluginNotFound(let key):
            return "未在配置文件中找到插件项：\(key)"
        }
    }
}

/// Safely reads and updates built-in plugin toggles in Codex (`config.toml`) and Claude Code (`settings.json`).
public struct PluginConfigManager: Sendable {
    public let codexConfigURL: URL
    public let claudeSettingsURL: URL

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.codexConfigURL = homeDirectory.appendingPathComponent(".codex/config.toml", isDirectory: false)
        self.claudeSettingsURL = homeDirectory.appendingPathComponent(".claude/settings.json", isDirectory: false)
    }

    public init(codexConfigURL: URL, claudeSettingsURL: URL) {
        self.codexConfigURL = codexConfigURL
        self.claudeSettingsURL = claudeSettingsURL
    }

    public func loadAllPlugins() -> [PluginItem] {
        var result: [PluginItem] = []
        if let codex = try? loadCodexPlugins() {
            result.append(contentsOf: codex)
        }
        if let claude = try? loadClaudePlugins() {
            result.append(contentsOf: claude)
        }
        return result
    }

    public func setPluginEnabled(_ plugin: PluginItem, enabled: Bool) throws {
        switch plugin.provider {
        case .codex:
            try setCodexPluginEnabled(pluginKey: plugin.pluginKey, enabled: enabled)
        case .claude:
            try setClaudePluginEnabled(pluginKey: plugin.pluginKey, enabled: enabled)
        }
    }

    // MARK: - Codex (TOML, line-preserving surgical update)

    public func loadCodexPlugins() throws -> [PluginItem] {
        guard FileManager.default.fileExists(atPath: codexConfigURL.path) else {
            return []
        }
        let content = try String(contentsOf: codexConfigURL, encoding: .utf8)
        let lines = content.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        var items: [PluginItem] = []
        var currentPluginKey: String?
        var currentEnabled: Bool?

        func flushCurrent() {
            if let key = currentPluginKey {
                items.append(
                    PluginItem(
                        provider: .codex,
                        pluginKey: key,
                        isEnabled: currentEnabled ?? false,
                        configURL: codexConfigURL
                    )
                )
            }
            currentPluginKey = nil
            currentEnabled = nil
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                flushCurrent()
                currentPluginKey = Self.parseCodexPluginSectionHeader(trimmed)
                continue
            }

            if currentPluginKey != nil, !trimmed.isEmpty, !trimmed.hasPrefix("#") {
                if let enabledValue = Self.parseEnabledAssignment(trimmed) {
                    currentEnabled = enabledValue
                }
            }
        }
        flushCurrent()

        return items.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    public func setCodexPluginEnabled(pluginKey: String, enabled: Bool) throws {
        guard FileManager.default.fileExists(atPath: codexConfigURL.path) else {
            throw PluginConfigError.configFileNotFound(codexConfigURL)
        }

        let original = try String(contentsOf: codexConfigURL, encoding: .utf8)
        let usesCRLF = original.contains("\r\n")
        let lineEnding = usesCRLF ? "\r\n" : "\n"
        var lines = original.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        var inTargetSection = false
        var foundSection = false
        var updatedEnabledLine = false
        var sectionInsertIndex: Int?

        for index in lines.indices {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                if inTargetSection {
                    if !updatedEnabledLine, let insertAt = sectionInsertIndex {
                        lines.insert("enabled = \(enabled)", at: insertAt)
                        updatedEnabledLine = true
                    }
                    break
                }
                if Self.parseCodexPluginSectionHeader(trimmed) == pluginKey {
                    inTargetSection = true
                    foundSection = true
                    sectionInsertIndex = index + 1
                }
                continue
            }

            if inTargetSection {
                if !trimmed.isEmpty && !trimmed.hasPrefix("#") {
                    sectionInsertIndex = index + 1
                    if Self.parseEnabledAssignment(trimmed) != nil {
                        lines[index] = "enabled = \(enabled)"
                        updatedEnabledLine = true
                        break
                    }
                }
            }
        }

        guard foundSection else {
            throw PluginConfigError.pluginNotFound(pluginKey)
        }

        if !updatedEnabledLine, let insertAt = sectionInsertIndex {
            lines.insert("enabled = \(enabled)", at: insertAt)
        }

        let updatedContent = lines.joined(separator: lineEnding)
        try updatedContent.write(to: codexConfigURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Claude Code (JSON, structure-preserving update)

    public func loadClaudePlugins() throws -> [PluginItem] {
        guard FileManager.default.fileExists(atPath: claudeSettingsURL.path) else {
            return []
        }
        let data = try Data(contentsOf: claudeSettingsURL)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PluginConfigError.invalidConfigFormat("settings.json 根节点不是 JSON 对象")
        }

        guard let enabledPlugins = root["enabledPlugins"] as? [String: Any] else {
            return []
        }

        return enabledPlugins.compactMap { key, value -> PluginItem? in
            guard let boolValue = value as? Bool else { return nil }
            return PluginItem(
                provider: .claude,
                pluginKey: key,
                isEnabled: boolValue,
                configURL: claudeSettingsURL
            )
        }
        .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    public func setClaudePluginEnabled(pluginKey: String, enabled: Bool) throws {
        guard FileManager.default.fileExists(atPath: claudeSettingsURL.path) else {
            throw PluginConfigError.configFileNotFound(claudeSettingsURL)
        }
        let data = try Data(contentsOf: claudeSettingsURL)
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PluginConfigError.invalidConfigFormat("settings.json 根节点不是 JSON 对象")
        }

        var enabledPlugins = (root["enabledPlugins"] as? [String: Any]) ?? [:]
        enabledPlugins[pluginKey] = enabled
        root["enabledPlugins"] = enabledPlugins

        let outputData = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try outputData.write(to: claudeSettingsURL, options: [.atomic])
    }

    // MARK: - TOML Helpers

    static func parseCodexPluginSectionHeader(_ trimmedLine: String) -> String? {
        guard trimmedLine.hasPrefix("[") && trimmedLine.hasSuffix("]") else { return nil }
        let inner = String(trimmedLine.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        guard inner.hasPrefix("plugins.") else { return nil }
        var key = String(inner.dropFirst("plugins.".count)).trimmingCharacters(in: .whitespaces)
        if (key.hasPrefix("\"") && key.hasSuffix("\"")) || (key.hasPrefix("'") && key.hasSuffix("'")) {
            key = String(key.dropFirst().dropLast())
        }
        return key.isEmpty ? nil : key
    }

    static func parseEnabledAssignment(_ trimmedLine: String) -> Bool? {
        guard let eqIndex = trimmedLine.firstIndex(of: "=") else { return nil }
        let lhs = String(trimmedLine[..<eqIndex]).trimmingCharacters(in: .whitespaces)
        guard lhs == "enabled" else { return nil }
        var rhs = String(trimmedLine[trimmedLine.index(after: eqIndex)...]).trimmingCharacters(in: .whitespaces)
        if let commentIdx = rhs.firstIndex(of: "#") {
            rhs = String(rhs[..<commentIdx]).trimmingCharacters(in: .whitespaces)
        }
        switch rhs {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }
}
