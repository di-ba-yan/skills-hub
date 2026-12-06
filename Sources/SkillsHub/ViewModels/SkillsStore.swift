import AppKit
import Foundation
import Observation
import SkillsHubCore

public enum SidebarSelection: Hashable, Sendable {
    case all
    case registry
    case group(String)
    case project(ProjectItem.ID)
    case plugins
    case gitStatus
    case environment
}

@MainActor
@Observable
public final class SkillsStore {
    public private(set) var skills: [SkillItem] = []
    public private(set) var groups: [String] = []
    public private(set) var projects: [ProjectItem] = []
    public private(set) var plugins: [PluginItem] = []
    public private(set) var gitStatus: GitStatusSnapshot = .notARepository
    public private(set) var skillsRootExists: Bool = false
    public private(set) var statuses: [SkillItem.ID: [AgentTarget.ID: SymlinkStatus]] = [:]
    public private(set) var projectStatuses: [ProjectItem.ID: [SkillItem.ID: SymlinkStatus]] = [:]

    public var selectedSidebarItem: SidebarSelection? = .all
    public var selectedSkillID: SkillItem.ID?
    public var selectedPluginID: PluginItem.ID?
    public var searchText: String = ""
    public var commitMessage: String = ""
    public var isGitBusy: Bool = false
    public var isShowingCloneSheet: Bool = false
    public var lastErrorMessage: String?

    public var registryLeaderboard: RegistryLeaderboard = .allTime
    public var registrySearchText: String = ""
    public private(set) var registrySkills: [RegistrySkillItem] = []
    public var selectedRegistrySkillID: RegistrySkillItem.ID?
    public private(set) var isLoadingRegistry: Bool = false
    public private(set) var registryErrorMessage: String?
    public private(set) var installingRegistrySkillIDs: Set<String> = []
    public private(set) var registryPreviewMarkdown: [String: String] = [:]
    public private(set) var loadingRegistryPreviewIDs: Set<String> = []
    public var pendingInstallRegistrySkill: RegistrySkillItem?

    public private(set) var allAgentTargets: [AgentTarget] = []
    public private(set) var agentTargets: [AgentTarget] = []
    private let builtInAgentTargets: [AgentTarget]
    private let settingsStore: AppSettingsStore
    private var scanner: SkillScanner
    private let symlinkManager: SymlinkManager
    private let projectStore: ProjectStore
    private let pluginManager: PluginConfigManager
    private let registryService: SkillRegistryService
    private var gitManager: GitRepositoryManager
    private var directoryWatcher: DirectoryWatcher?

    public init(
        settingsStore: AppSettingsStore = AppSettingsStore(),
        symlinkManager: SymlinkManager = SymlinkManager(),
        projectStore: ProjectStore = ProjectStore(),
        pluginManager: PluginConfigManager = PluginConfigManager(),
        registryService: SkillRegistryService = SkillRegistryService(),
        agentTargets: [AgentTarget] = AgentTarget.defaultTargets(),
        enableWatcher: Bool = true
    ) {
        self.settingsStore = settingsStore
        let rootURL = settingsStore.skillsRootURL
        self.scanner = SkillScanner(rootURL: rootURL)
        self.symlinkManager = symlinkManager
        self.projectStore = projectStore
        self.pluginManager = pluginManager
        self.registryService = registryService
        self.gitManager = GitRepositoryManager(repositoryURL: rootURL)
        self.builtInAgentTargets = agentTargets
        self.projects = projectStore.load()

        if enableWatcher {
            self.directoryWatcher = DirectoryWatcher { [weak self] in
                Task { @MainActor [weak self] in
                    self?.reload()
                }
            }
        }

        reload()
    }

    public var selectedProject: ProjectItem? {
        guard case .project(let id) = selectedSidebarItem else { return nil }
        return projects.first { $0.id == id }
    }

    public var navigationTitle: String {
        switch selectedSidebarItem {
        case .all, .none:
            return "全部 Skills"
        case .registry:
            return "技能市场"
        case .group(let name):
            return name
        case .project(let id):
            return projects.first(where: { $0.id == id })?.name ?? "项目"
        case .plugins:
            return "插件开关"
        case .gitStatus:
            return "仓库 Git"
        case .environment:
            return "环境与设置"
        }
    }

    public var skillsRootURL: URL {
        settingsStore.skillsRootURL
    }

    public var defaultSkillsRootURL: URL {
        settingsStore.defaultSkillsRootURL
    }

    public var codexConfigURL: URL {
        pluginManager.codexConfigURL
    }

    public var claudeSettingsURL: URL {
        pluginManager.claudeSettingsURL
    }

    public var selectedPlugin: PluginItem? {
        guard let selectedPluginID else { return nil }
        return plugins.first { $0.id == selectedPluginID }
    }

    public var filteredSkills: [SkillItem] {
        let baseFiltered: [SkillItem]
        switch selectedSidebarItem {
        case .group(let groupName):
            baseFiltered = skills.filter { $0.group == groupName }
        case .all, .registry, .project, .plugins, .gitStatus, .environment, .none:
            baseFiltered = skills
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return baseFiltered }

        return baseFiltered.filter { skill in
            skill.name.localizedCaseInsensitiveContains(query)
                || skill.group.localizedCaseInsensitiveContains(query)
                || skill.description.localizedCaseInsensitiveContains(query)
        }
    }

    public var selectedSkill: SkillItem? {
        guard let selectedSkillID else { return nil }
        return skills.first { $0.id == selectedSkillID }
    }

    public func skillCount(for group: String) -> Int {
        skills.filter { $0.group == group }.count
    }

    public func status(for skill: SkillItem, target: AgentTarget) -> SymlinkStatus {
        statuses[skill.id]?[target.id] ?? .notLinked
    }

    public func projectStatus(for skill: SkillItem, project: ProjectItem) -> SymlinkStatus {
        projectStatuses[project.id]?[skill.id] ?? .notLinked
    }

    public func linkedCount(for target: AgentTarget) -> Int {
        skills.filter { status(for: $0, target: target).isLinkedToSource }.count
    }

    public func mountedCount(for project: ProjectItem) -> Int {
        skills.filter { projectStatus(for: $0, project: project).isLinkedToSource }.count
    }

    public func reload() {
        refreshAgentTargets()
        do {
            skillsRootExists = scanner.rootExists
            let result = try scanner.scan()
            skills = result.skills
            groups = result.groups

            var updatedStatuses: [SkillItem.ID: [AgentTarget.ID: SymlinkStatus]] = [:]
            for skill in result.skills {
                var perTarget: [AgentTarget.ID: SymlinkStatus] = [:]
                for target in agentTargets {
                    perTarget[target.id] = symlinkManager.status(for: skill, in: target)
                }
                updatedStatuses[skill.id] = perTarget
            }
            statuses = updatedStatuses

            var updatedProjectStatuses: [ProjectItem.ID: [SkillItem.ID: SymlinkStatus]] = [:]
            for project in projects {
                var perSkill: [SkillItem.ID: SymlinkStatus] = [:]
                for skill in result.skills {
                    perSkill[skill.id] = symlinkManager.status(for: skill, in: project)
                }
                updatedProjectStatuses[project.id] = perSkill
            }
            projectStatuses = updatedProjectStatuses

            if let currentID = selectedSkillID, !skills.contains(where: { $0.id == currentID }) {
                selectedSkillID = skills.first?.id
            } else if selectedSkillID == nil {
                selectedSkillID = skills.first?.id
            }

            plugins = pluginManager.loadAllPlugins()
            if let currentPluginID = selectedPluginID, !plugins.contains(where: { $0.id == currentPluginID }) {
                selectedPluginID = plugins.first?.id
            } else if selectedPluginID == nil {
                selectedPluginID = plugins.first?.id
            }

            refreshGitStatus()
            refreshWatchedDirectories()
        } catch {
            lastErrorMessage = "扫描 Skill 仓库失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Plugin Actions

    public func setPluginEnabled(_ enabled: Bool, plugin: PluginItem) {
        do {
            try pluginManager.setPluginEnabled(plugin, enabled: enabled)
            plugins = pluginManager.loadAllPlugins()
        } catch {
            lastErrorMessage = error.localizedDescription
            plugins = pluginManager.loadAllPlugins()
        }
    }

    public func togglePlugin(_ plugin: PluginItem) {
        setPluginEnabled(!plugin.isEnabled, plugin: plugin)
    }

    // MARK: - Git Actions

    public func refreshGitStatus() {
        let manager = gitManager
        Task { [weak self] in
            let snapshot = await Task.detached(priority: .utility) {
                manager.inspectStatus()
            }.value
            self?.gitStatus = snapshot
        }
    }

    public func initializeGitRepository() {
        runGitTask { manager in
            try manager.initializeRepository()
        }
    }

    public func commitAllChanges() {
        let message = commitMessage
        runGitTask(onSuccess: { store in
            store.commitMessage = ""
        }) { manager in
            try manager.commitAll(message: message)
        }
    }

    public func pushRepository() {
        runGitTask { manager in
            try manager.push()
        }
    }

    private func runGitTask(
        onSuccess: (@MainActor (SkillsStore) -> Void)? = nil,
        operation: @escaping @Sendable (GitRepositoryManager) throws -> Void
    ) {
        isGitBusy = true
        let manager = gitManager
        Task { [weak self] in
            do {
                let snapshot = try await Task.detached(priority: .userInitiated) {
                    try operation(manager)
                    return manager.inspectStatus()
                }.value
                guard let self else { return }
                self.gitStatus = snapshot
                onSuccess?(self)
                self.isGitBusy = false
            } catch {
                guard let self else { return }
                self.lastErrorMessage = error.localizedDescription
                self.isGitBusy = false
            }
        }
    }

    // MARK: - Global Agent Actions

    public func setEnabled(_ enabled: Bool, skill: SkillItem, target: AgentTarget) {
        do {
            if enabled {
                try symlinkManager.enable(skill, in: target, replaceExistingSymlink: true)
            } else {
                try symlinkManager.disable(skill, in: target)
            }
            refreshStatuses(for: skill)
        } catch {
            lastErrorMessage = error.localizedDescription
            refreshStatuses(for: skill)
        }
    }

    public func toggle(skill: SkillItem, target: AgentTarget) {
        let current = status(for: skill, target: target)
        setEnabled(!current.isLinkedToSource, skill: skill, target: target)
    }

    public func batchSetEnabled(_ enabled: Bool, for target: AgentTarget) {
        var conflicts: [String] = []
        for skill in filteredSkills {
            do {
                if enabled {
                    try symlinkManager.enable(skill, in: target, replaceExistingSymlink: true)
                } else if status(for: skill, target: target).isLinkedToSource {
                    try symlinkManager.disable(skill, in: target)
                }
            } catch {
                conflicts.append("\(skill.name): \(error.localizedDescription)")
            }
        }
        reload()
        if !conflicts.isEmpty {
            lastErrorMessage = conflicts.joined(separator: "\n")
        }
    }

    // MARK: - Project Actions

    public func pickAndAddProject() {
        let panel = NSOpenPanel()
        panel.title = "选择项目根目录"
        panel.prompt = "添加项目"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url {
            addProject(url: url)
        }
    }

    public func pickProjectAndMount(skill: SkillItem) {
        let panel = NSOpenPanel()
        panel.title = "选择要挂载「\(skill.name)」的项目目录"
        panel.prompt = "挂载到此项目"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url {
            let item = ProjectItem(url: url)
            if !projects.contains(where: { $0.id == item.id }) {
                projects.append(item)
                projects.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                try? projectStore.save(projects)
            }
            setProjectEnabled(true, skill: skill, project: item)
            reload()
        }
    }

    public func addProject(url: URL) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            lastErrorMessage = "所选路径不是有效目录：\(url.path)"
            return
        }

        let item = ProjectItem(url: url)
        if !projects.contains(where: { $0.id == item.id }) {
            projects.append(item)
            projects.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            do {
                try projectStore.save(projects)
            } catch {
                lastErrorMessage = "保存项目列表失败：\(error.localizedDescription)"
            }
        }
        selectedSidebarItem = .project(item.id)
        reload()
    }

    public func removeProject(_ project: ProjectItem) {
        projects.removeAll { $0.id == project.id }
        projectStatuses.removeValue(forKey: project.id)
        if case .project(let id) = selectedSidebarItem, id == project.id {
            selectedSidebarItem = .all
        }
        do {
            try projectStore.save(projects)
        } catch {
            lastErrorMessage = "保存项目列表失败：\(error.localizedDescription)"
        }
        refreshWatchedDirectories()
    }

    public func setProjectEnabled(_ enabled: Bool, skill: SkillItem, project: ProjectItem) {
        do {
            if enabled {
                try symlinkManager.enable(skill, in: project, ensureClaudeCompatLink: true)
            } else {
                try symlinkManager.disable(skill, in: project)
            }
            refreshProjectStatus(for: skill, project: project)
            refreshWatchedDirectories()
        } catch {
            lastErrorMessage = error.localizedDescription
            refreshProjectStatus(for: skill, project: project)
        }
    }

    public func toggleProject(skill: SkillItem, project: ProjectItem) {
        let current = projectStatus(for: skill, project: project)
        setProjectEnabled(!current.isLinkedToSource, skill: skill, project: project)
    }

    public func batchSetProjectEnabled(_ enabled: Bool, skills targetSkills: [SkillItem], project: ProjectItem) {
        var conflicts: [String] = []
        for skill in targetSkills {
            do {
                if enabled {
                    try symlinkManager.enable(skill, in: project, ensureClaudeCompatLink: true)
                } else if projectStatus(for: skill, project: project).isLinkedToSource {
                    try symlinkManager.disable(skill, in: project)
                }
            } catch {
                conflicts.append("\(skill.name): \(error.localizedDescription)")
            }
        }
        reload()
        if !conflicts.isEmpty {
            lastErrorMessage = conflicts.joined(separator: "\n")
        }
    }

    public func isClaudeCompatibilityLinked(in project: ProjectItem) -> Bool {
        symlinkManager.isClaudeCompatibilityLinked(in: project)
    }

    public func isGitExcludeConfigured(in project: ProjectItem) -> Bool {
        symlinkManager.isGitExcludeConfigured(in: project)
    }

    public func configureGitExclude(for project: ProjectItem) {
        do {
            try symlinkManager.ensureGitExclude(in: project)
            reload()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Environment & Bootstrap Actions

    public func bootstrapDefaultRepository() {
        do {
            try SkillScanner.bootstrapDefaultRepository(at: skillsRootURL)
            reload()
        } catch {
            lastErrorMessage = "创建默认仓库失败：\(error.localizedDescription)"
        }
    }

    public func pickSkillsRootDirectory() {
        let panel = NSOpenPanel()
        panel.title = "选择统一 Skill 源目录"
        panel.prompt = "设为源目录"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url {
            updateSkillsRoot(url)
        }
    }

    public func updateSkillsRoot(_ url: URL) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            lastErrorMessage = "所选路径不是有效目录：\(url.path)"
            return
        }
        settingsStore.skillsRootURL = url
        scanner = SkillScanner(rootURL: url)
        gitManager = GitRepositoryManager(repositoryURL: url)
        reload()
    }

    public func resetSkillsRootToDefault() {
        settingsStore.resetSkillsRootToDefault()
        let defaultURL = settingsStore.skillsRootURL
        scanner = SkillScanner(rootURL: defaultURL)
        gitManager = GitRepositoryManager(repositoryURL: defaultURL)
        reload()
    }

    public func cloneSkillsRepository(from remoteURL: String, to destinationURL: URL) {
        isGitBusy = true
        Task { [weak self] in
            do {
                try await Task.detached(priority: .userInitiated) {
                    try GitRepositoryManager.cloneRepository(from: remoteURL, to: destinationURL)
                }.value
                guard let self else { return }
                self.isGitBusy = false
                self.isShowingCloneSheet = false
                self.updateSkillsRoot(destinationURL)
            } catch {
                guard let self else { return }
                self.isGitBusy = false
                self.lastErrorMessage = error.localizedDescription
            }
        }
    }

    public func directoryExists(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    public func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    public func ensureAgentDirectoryExists(_ target: AgentTarget) {
        do {
            try FileManager.default.createDirectory(at: target.skillsDirectoryURL, withIntermediateDirectories: true)
            reload()
        } catch {
            lastErrorMessage = "创建目录失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Agent Visibility & Custom Targets

    public func isAgentEnabled(_ target: AgentTarget) -> Bool {
        settingsStore.isAgentEnabled(target.id)
    }

    public func setAgentEnabled(_ enabled: Bool, target: AgentTarget) {
        settingsStore.setAgentEnabled(enabled, id: target.id)
        reload()
    }

    public func enableAllAgents() {
        settingsStore.disabledAgentIDs = []
        reload()
    }

    public func enableOnlyDetectedAgents() {
        var disabled: Set<String> = []
        for target in allAgentTargets {
            let skillsExists = directoryExists(target.skillsDirectoryURL)
            let parentExists = directoryExists(target.skillsDirectoryURL.deletingLastPathComponent())
            if !skillsExists && !parentExists {
                disabled.insert(target.id)
            }
        }
        settingsStore.disabledAgentIDs = disabled
        reload()
    }

    public func addCustomAgent(
        displayName: String,
        shortLabel: String,
        skillsDirectoryURL: URL,
        ignoredEntryNames: Set<String> = []
    ) {
        _ = settingsStore.addCustomAgent(
            displayName: displayName,
            shortLabel: shortLabel,
            skillsDirectoryURL: skillsDirectoryURL,
            ignoredEntryNames: ignoredEntryNames
        )
        reload()
    }

    public func removeCustomAgent(_ target: AgentTarget) {
        guard target.isCustom else { return }
        settingsStore.removeCustomAgent(id: target.id)
        reload()
    }

    public func pickCustomAgentDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = "选择自定义 Agent 的全局 skills 目录"
        guard panel.runModal() == .OK else { return nil }
        return panel.url?.standardizedFileURL
    }

    private func refreshAgentTargets() {
        allAgentTargets = settingsStore.allAgentTargets(builtInTargets: builtInAgentTargets)
        agentTargets = settingsStore.enabledAgentTargets(builtInTargets: builtInAgentTargets)
    }

    // MARK: - Skill Registry

    public var selectedRegistrySkill: RegistrySkillItem? {
        guard let selectedRegistrySkillID else { return nil }
        return registrySkills.first { $0.id == selectedRegistrySkillID }
    }

    public func localSkill(matching item: RegistrySkillItem) -> SkillItem? {
        skills.first { $0.directoryName == item.skillId || $0.name == item.name }
    }

    public func jumpToLocalSkill(_ skill: SkillItem) {
        selectedSidebarItem = .all
        selectedSkillID = skill.id
    }

    public func loadRegistrySkills(force: Bool = false) {
        if !force && isLoadingRegistry {
            return
        }
        let query = registrySearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let leaderboard = registryLeaderboard
        isLoadingRegistry = true
        registryErrorMessage = nil

        Task { [weak self] in
            guard let self else { return }
            do {
                let items: [RegistrySkillItem]
                if query.isEmpty {
                    items = try await self.registryService.fetchLeaderboard(leaderboard, page: 0)
                } else {
                    items = try await self.registryService.search(query: query, limit: 30)
                }
                self.registrySkills = items
                self.isLoadingRegistry = false
                if let currentID = self.selectedRegistrySkillID,
                   !items.contains(where: { $0.id == currentID }) {
                    self.selectedRegistrySkillID = items.first?.id
                } else if self.selectedRegistrySkillID == nil {
                    self.selectedRegistrySkillID = items.first?.id
                }
                if let selected = self.selectedRegistrySkill {
                    self.loadRegistryPreview(for: selected)
                }
            } catch {
                self.isLoadingRegistry = false
                self.registryErrorMessage = error.localizedDescription
            }
        }
    }

    public func loadRegistryPreview(for item: RegistrySkillItem) {
        if registryPreviewMarkdown[item.id] != nil || loadingRegistryPreviewIDs.contains(item.id) {
            return
        }
        loadingRegistryPreviewIDs.insert(item.id)
        Task { [weak self] in
            guard let self else { return }
            let markdown = await self.registryService.fetchPreviewMarkdown(for: item)
            self.loadingRegistryPreviewIDs.remove(item.id)
            if let markdown {
                self.registryPreviewMarkdown[item.id] = markdown
            }
        }
    }

    public func installRegistrySkill(
        _ item: RegistrySkillItem,
        intoGroup group: String,
        enableForTargets targets: [AgentTarget]
    ) {
        guard !installingRegistrySkillIDs.contains(item.id) else { return }
        installingRegistrySkillIDs.insert(item.id)
        let rootURL = skillsRootURL
        let service = registryService

        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await Task.detached(priority: .userInitiated) {
                    try service.install(item, into: rootURL, group: group)
                }.value
                self.installingRegistrySkillIDs.remove(item.id)
                self.pendingInstallRegistrySkill = nil
                self.reload()

                if !targets.isEmpty, let installed = self.localSkill(matching: item) {
                    for target in targets {
                        self.setEnabled(true, skill: installed, target: target)
                    }
                }
            } catch {
                self.installingRegistrySkillIDs.remove(item.id)
                self.lastErrorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Refresh & System Helpers

    public func refreshStatuses(for skill: SkillItem) {
        var perTarget: [AgentTarget.ID: SymlinkStatus] = [:]
        for target in agentTargets {
            perTarget[target.id] = symlinkManager.status(for: skill, in: target)
        }
        statuses[skill.id] = perTarget
    }

    public func refreshProjectStatus(for skill: SkillItem, project: ProjectItem) {
        var perSkill = projectStatuses[project.id] ?? [:]
        perSkill[skill.id] = symlinkManager.status(for: skill, in: project)
        projectStatuses[project.id] = perSkill
    }

    public func linkURL(for skill: SkillItem, target: AgentTarget) -> URL {
        symlinkManager.linkURL(for: skill, in: target)
    }

    public func projectLinkURL(for skill: SkillItem, project: ProjectItem) -> URL {
        symlinkManager.linkURL(for: skill, in: project)
    }

    public func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func openInTerminal(_ directoryURL: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Terminal", directoryURL.path]
        try? process.run()
    }

    private func refreshWatchedDirectories() {
        guard let directoryWatcher else { return }
        var dirs: [URL] = [scanner.rootURL]
        dirs.append(contentsOf: groups.map { scanner.rootURL.appendingPathComponent($0, isDirectory: true) })
        dirs.append(contentsOf: agentTargets.map(\.skillsDirectoryURL))
        for project in projects {
            dirs.append(project.agentsSkillsURL)
            dirs.append(project.url)
        }
        directoryWatcher.watch(directories: dirs)
    }
}
