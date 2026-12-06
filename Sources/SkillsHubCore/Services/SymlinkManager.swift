import Darwin
import Foundation

public enum SymlinkError: LocalizedError, Equatable {
    case ignoredTargetName(String)
    case conflictEntityExists(URL)
    case refusingToDeleteNonSymlink(URL)
    case filesystemError(String)

    public var errorDescription: String? {
        switch self {
        case .ignoredTargetName(let name):
            return "受保护的系统目录名，已禁止操作：\(name)"
        case .conflictEntityExists(let url):
            return "目标位置存在实体目录或文件，无法覆盖：\(url.path)"
        case .refusingToDeleteNonSymlink(let url):
            return "安全拦截：目标不是软链接，拒绝删除实体路径 \(url.path)"
        case .filesystemError(let message):
            return message
        }
    }
}

/// Stateless filesystem manager that inspects and mutates flat symlinks in agent directories.
public struct SymlinkManager: Sendable {
    public init() {}

    public func linkURL(for skill: SkillItem, in target: AgentTarget) -> URL {
        target.skillsDirectoryURL.appendingPathComponent(skill.directoryName, isDirectory: false)
    }

    public func status(for skill: SkillItem, in target: AgentTarget) -> SymlinkStatus {
        guard !target.ignoredEntryNames.contains(skill.directoryName) else {
            return .notLinked
        }

        let candidateURL = linkURL(for: skill, in: target)
        var statInfo = stat()
        guard lstat(candidateURL.path, &statInfo) == 0 else {
            return .notLinked
        }

        let isSymlink = (statInfo.st_mode & S_IFMT) == S_IFLNK
        guard isSymlink else {
            return .conflictEntity
        }

        let fileManager = FileManager.default
        guard let rawDestination = try? fileManager.destinationOfSymbolicLink(atPath: candidateURL.path) else {
            return .linkedElsewhere(destinationPath: "(无法解析)")
        }

        let resolvedDestinationURL = URL(
            fileURLWithPath: rawDestination,
            relativeTo: target.skillsDirectoryURL
        ).standardizedFileURL.resolvingSymlinksInPath()

        let expectedSourceURL = skill.sourceURL.standardizedFileURL.resolvingSymlinksInPath()
        if resolvedDestinationURL.path == expectedSourceURL.path {
            return .linked
        }
        return .linkedElsewhere(destinationPath: resolvedDestinationURL.path)
    }

    public func enable(
        _ skill: SkillItem,
        in target: AgentTarget,
        replaceExistingSymlink: Bool = true
    ) throws {
        guard !target.ignoredEntryNames.contains(skill.directoryName) else {
            throw SymlinkError.ignoredTargetName(skill.directoryName)
        }

        let destinationLinkURL = linkURL(for: skill, in: target)
        let currentStatus = status(for: skill, in: target)

        switch currentStatus {
        case .linked:
            return
        case .conflictEntity:
            throw SymlinkError.conflictEntityExists(destinationLinkURL)
        case .linkedElsewhere:
            if replaceExistingSymlink {
                try safelyRemoveSymlink(at: destinationLinkURL)
            } else {
                throw SymlinkError.conflictEntityExists(destinationLinkURL)
            }
        case .notLinked:
            break
        }

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(
                at: target.skillsDirectoryURL,
                withIntermediateDirectories: true
            )
            try fileManager.createSymbolicLink(
                at: destinationLinkURL,
                withDestinationURL: skill.sourceURL
            )
        } catch {
            throw SymlinkError.filesystemError(error.localizedDescription)
        }
    }

    public func disable(_ skill: SkillItem, in target: AgentTarget) throws {
        guard !target.ignoredEntryNames.contains(skill.directoryName) else {
            throw SymlinkError.ignoredTargetName(skill.directoryName)
        }

        let destinationLinkURL = linkURL(for: skill, in: target)
        try safelyRemoveSymlink(at: destinationLinkURL)
    }

    private func safelyRemoveSymlink(at url: URL) throws {
        var statInfo = stat()
        guard lstat(url.path, &statInfo) == 0 else {
            if errno == ENOENT {
                return
            }
            throw SymlinkError.filesystemError("无法读取路径状态：\(url.path)")
        }

        let isSymlink = (statInfo.st_mode & S_IFMT) == S_IFLNK
        guard isSymlink else {
            throw SymlinkError.refusingToDeleteNonSymlink(url)
        }

        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw SymlinkError.filesystemError(error.localizedDescription)
        }
    }

    // MARK: - Project-Level Mounting

    public func projectAgentTarget(for project: ProjectItem) -> AgentTarget {
        AgentTarget(
            id: "project:\(project.id)",
            displayName: project.name,
            shortLabel: "P",
            skillsDirectoryURL: project.agentsSkillsURL
        )
    }

    public func status(for skill: SkillItem, in project: ProjectItem) -> SymlinkStatus {
        status(for: skill, in: projectAgentTarget(for: project))
    }

    public func linkURL(for skill: SkillItem, in project: ProjectItem) -> URL {
        linkURL(for: skill, in: projectAgentTarget(for: project))
    }

    public func enable(
        _ skill: SkillItem,
        in project: ProjectItem,
        ensureClaudeCompatLink: Bool = true
    ) throws {
        try enable(skill, in: projectAgentTarget(for: project), replaceExistingSymlink: true)
        if ensureClaudeCompatLink {
            try ensureClaudeCompatibilitySymlink(in: project)
        }
    }

    public func disable(_ skill: SkillItem, in project: ProjectItem) throws {
        try disable(skill, in: projectAgentTarget(for: project))
    }

    /// Creates `<project>/.claude/skills -> ../.agents/skills` if `<project>/.claude/skills` does not exist.
    public func ensureClaudeCompatibilitySymlink(in project: ProjectItem) throws {
        let claudeSkillsURL = project.claudeSkillsURL
        var statInfo = stat()
        if lstat(claudeSkillsURL.path, &statInfo) == 0 {
            // Already exists (either symlink or real dir); never overwrite.
            return
        }

        let fm = FileManager.default
        let claudeDir = claudeSkillsURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: claudeDir, withIntermediateDirectories: true)
            try fm.createSymbolicLink(
                atPath: claudeSkillsURL.path,
                withDestinationPath: "../.agents/skills"
            )
        } catch {
            throw SymlinkError.filesystemError("创建 .claude/skills 兼容软链失败：\(error.localizedDescription)")
        }
    }

    public func isClaudeCompatibilityLinked(in project: ProjectItem) -> Bool {
        var statInfo = stat()
        guard lstat(project.claudeSkillsURL.path, &statInfo) == 0,
              (statInfo.st_mode & S_IFMT) == S_IFLNK else {
            return false
        }
        let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: project.claudeSkillsURL.path)
        return dest == "../.agents/skills"
    }

    public func isGitExcludeConfigured(in project: ProjectItem) -> Bool {
        guard project.hasGitRepository,
              let content = try? String(contentsOf: project.gitExcludeURL, encoding: .utf8) else {
            return false
        }
        let lines = Set(content.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) })
        return lines.contains(".agents/skills") && lines.contains(".claude/skills")
    }

    public func ensureGitExclude(in project: ProjectItem) throws {
        guard project.hasGitRepository else {
            throw SymlinkError.filesystemError("当前项目不是 Git 仓库（未找到 .git 目录）")
        }

        let excludeURL = project.gitExcludeURL
        let infoDir = excludeURL.deletingLastPathComponent()
        let fm = FileManager.default
        try fm.createDirectory(at: infoDir, withIntermediateDirectories: true)

        let existing = (try? String(contentsOf: excludeURL, encoding: .utf8)) ?? ""
        let existingLines = Set(existing.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) })

        let requiredEntries = [".agents/skills", ".claude/skills"]
        let missing = requiredEntries.filter { !existingLines.contains($0) }
        guard !missing.isEmpty else { return }

        var updated = existing
        if !updated.isEmpty && !updated.hasSuffix("\n") {
            updated.append("\n")
        }
        updated.append(missing.joined(separator: "\n"))
        updated.append("\n")

        try updated.write(to: excludeURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Scattered Skill Discovery & Adoption

    public struct ScatteredSkillCandidate: Identifiable, Hashable, Sendable {
        public let id: String
        public let agentTarget: AgentTarget
        public let directoryName: String
        public let sourceEntityURL: URL
        public let suggestedGroup: String
        public let alreadyExistsInSuggestedGroup: Bool

        public init(
            agentTarget: AgentTarget,
            directoryName: String,
            sourceEntityURL: URL,
            suggestedGroup: String,
            alreadyExistsInSuggestedGroup: Bool
        ) {
            self.id = "\(agentTarget.id):\(directoryName)"
            self.agentTarget = agentTarget
            self.directoryName = directoryName
            self.sourceEntityURL = sourceEntityURL
            self.suggestedGroup = suggestedGroup
            self.alreadyExistsInSuggestedGroup = alreadyExistsInSuggestedGroup
        }
    }

    /// Finds real (non-symlink) skill directories inside agent directories that are not yet managed by `~/my-skills/`.
    public func scanScatteredSkills(in targets: [AgentTarget], skillsRootURL: URL) -> [ScatteredSkillCandidate] {
        let fm = FileManager.default
        var candidates: [ScatteredSkillCandidate] = []

        for target in targets {
            guard let entries = try? fm.contentsOfDirectory(
                at: target.skillsDirectoryURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for entryURL in entries {
                let name = entryURL.lastPathComponent
                guard !target.ignoredEntryNames.contains(name) else { continue }

                var statInfo = stat()
                guard lstat(entryURL.path, &statInfo) == 0 else { continue }
                let mode = statInfo.st_mode & S_IFMT
                guard mode == S_IFDIR else { continue }

                let markdownURL = entryURL.appendingPathComponent("SKILL.md", isDirectory: false)
                guard fm.fileExists(atPath: markdownURL.path) else { continue }

                let group = target.id
                let destURL = skillsRootURL
                    .appendingPathComponent(group, isDirectory: true)
                    .appendingPathComponent(name, isDirectory: true)
                let existsInHub = fm.fileExists(atPath: destURL.path)

                candidates.append(
                    ScatteredSkillCandidate(
                        agentTarget: target,
                        directoryName: name,
                        sourceEntityURL: entryURL.standardizedFileURL,
                        suggestedGroup: group,
                        alreadyExistsInSuggestedGroup: existsInHub
                    )
                )
            }
        }

        return candidates.sorted {
            if $0.agentTarget.id != $1.agentTarget.id {
                return $0.agentTarget.id < $1.agentTarget.id
            }
            return $0.directoryName.localizedCaseInsensitiveCompare($1.directoryName) == .orderedAscending
        }
    }

    /// Safely moves a scattered real skill directory into `skillsRootURL/<group>/<skill>` and leaves a symlink in place.
    public func adoptScatteredSkill(
        _ candidate: ScatteredSkillCandidate,
        intoGroup group: String? = nil,
        skillsRootURL: URL
    ) throws {
        let targetGroup = group ?? candidate.suggestedGroup
        let fm = FileManager.default

        var statInfo = stat()
        guard lstat(candidate.sourceEntityURL.path, &statInfo) == 0,
              (statInfo.st_mode & S_IFMT) == S_IFDIR else {
            throw SymlinkError.filesystemError("源路径已不存在或不是实体目录：\(candidate.sourceEntityURL.path)")
        }

        let groupURL = skillsRootURL.appendingPathComponent(targetGroup, isDirectory: true)
        let destinationURL = groupURL.appendingPathComponent(candidate.directoryName, isDirectory: true)

        if fm.fileExists(atPath: destinationURL.path) {
            throw SymlinkError.conflictEntityExists(destinationURL)
        }

        try fm.createDirectory(at: groupURL, withIntermediateDirectories: true)
        try fm.moveItem(at: candidate.sourceEntityURL, to: destinationURL)
        try fm.createSymbolicLink(at: candidate.sourceEntityURL, withDestinationURL: destinationURL)
    }
}
