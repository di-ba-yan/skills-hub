import Foundation

/// Scans the unified `~/my-skills/<group>/<skill>/` directory tree and parses `SKILL.md` metadata.
public struct SkillScanner: Sendable {
    public let rootURL: URL

    public init(rootURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".my-skills", isDirectory: true)) {
        self.rootURL = rootURL
    }

    public var rootExists: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: rootURL.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Initializes a brand-new `my-skills` repository with a starter example skill if it does not exist yet.
    public static func bootstrapDefaultRepository(at rootURL: URL) throws {
        let fm = FileManager.default
        let exampleDir = rootURL.appendingPathComponent("agents/hello-skill", isDirectory: true)
        try fm.createDirectory(at: exampleDir, withIntermediateDirectories: true)

        let exampleMarkdown = exampleDir.appendingPathComponent("SKILL.md", isDirectory: false)
        if !fm.fileExists(atPath: exampleMarkdown.path) {
            let starterContent = """
            ---
            name: hello-skill
            description: 示例 Skill：用于验证多智能体软链接同步是否正常工作。
            ---

            # Hello Skill

            这是一个自动生成的示例 Skill，你可以随时修改或删除它，或在 `\(rootURL.path)/<group>/<skill_name>/SKILL.md` 下添加更多 Skill。
            """
            try starterContent.write(to: exampleMarkdown, atomically: true, encoding: .utf8)
        }
    }

    public struct ScanResult: Sendable {
        public let skills: [SkillItem]
        public let groups: [String]
    }

    public func scan() throws -> ScanResult {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: rootURL.path) else {
            return ScanResult(skills: [], groups: [])
        }

        let groupURLs = try fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        var discoveredGroups: [String] = []
        var discoveredSkills: [SkillItem] = []

        for groupURL in groupURLs {
            let groupValues = try? groupURL.resourceValues(forKeys: [.isDirectoryKey])
            guard groupValues?.isDirectory == true else { continue }

            let groupName = groupURL.lastPathComponent
            let skillURLs = try fileManager.contentsOfDirectory(
                at: groupURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )

            var groupHasSkills = false
            for skillURL in skillURLs {
                let skillValues = try? skillURL.resourceValues(forKeys: [.isDirectoryKey])
                guard skillValues?.isDirectory == true else { continue }

                let markdownURL = skillURL.appendingPathComponent("SKILL.md", isDirectory: false)
                guard fileManager.fileExists(atPath: markdownURL.path) else { continue }

                groupHasSkills = true
                let rawContent = (try? String(contentsOf: markdownURL, encoding: .utf8)) ?? ""
                let parsed = Self.parseFrontmatter(from: rawContent)
                let directoryName = skillURL.lastPathComponent
                let displayName = parsed.name?.isEmpty == false ? parsed.name! : directoryName
                let description = parsed.description ?? ""
                let auxiliary = Self.scanAuxiliaryEntries(in: skillURL, fileManager: fileManager)

                discoveredSkills.append(
                    SkillItem(
                        group: groupName,
                        directoryName: directoryName,
                        name: displayName,
                        description: description,
                        sourceURL: skillURL.standardizedFileURL,
                        skillMarkdownURL: markdownURL.standardizedFileURL,
                        markdownContent: parsed.body,
                        auxiliaryEntries: auxiliary
                    )
                )
            }

            if groupHasSkills {
                discoveredGroups.append(groupName)
            }
        }

        discoveredGroups.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        discoveredSkills.sort {
            if $0.group != $1.group {
                return $0.group.localizedCaseInsensitiveCompare($1.group) == .orderedAscending
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }

        return ScanResult(skills: discoveredSkills, groups: discoveredGroups)
    }

    // MARK: - Helpers

    struct ParsedMarkdown {
        let name: String?
        let description: String?
        let body: String
    }

    static func parseFrontmatter(from content: String) -> ParsedMarkdown {
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else {
            return ParsedMarkdown(name: nil, description: nil, body: content)
        }

        var closingIndex: Int?
        for index in 1..<lines.count {
            if lines[index].trimmingCharacters(in: .whitespaces) == "---" {
                closingIndex = index
                break
            }
        }

        guard let endIndex = closingIndex else {
            return ParsedMarkdown(name: nil, description: nil, body: content)
        }

        var name: String?
        var description: String?

        let frontmatterLines = lines[1..<endIndex]
        for rawLine in frontmatterLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#"), let colonIndex = trimmed.firstIndex(of: ":") else {
                continue
            }

            let key = String(trimmed[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            var value = String(trimmed[trimmed.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
            value = stripQuotes(value)

            switch key {
            case "name":
                name = value
            case "description":
                description = value
            default:
                break
            }
        }

        let bodyLines = lines[(endIndex + 1)...]
        let body = bodyLines.joined(separator: "\n").trimmingCharacters(in: .newlines)
        return ParsedMarkdown(name: name, description: description, body: body)
    }

    private static func stripQuotes(_ value: String) -> String {
        guard value.count >= 2 else { return value }
        if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
            return String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func scanAuxiliaryEntries(in skillURL: URL, fileManager: FileManager) -> [AuxiliaryEntry] {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: skillURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return entries
            .filter { $0.lastPathComponent != "SKILL.md" }
            .map { url in
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                return AuxiliaryEntry(name: url.lastPathComponent, url: url, isDirectory: isDir)
            }
            .sorted {
                if $0.isDirectory != $1.isDirectory {
                    return $0.isDirectory && !$1.isDirectory
                }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
    }
}
