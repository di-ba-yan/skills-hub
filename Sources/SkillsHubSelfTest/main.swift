import Foundation
import SkillsHubCore

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func assertTrue(_ condition: Bool, _ message: String) throws {
    if !condition {
        throw TestFailure(description: "Assertion failed: \(message)")
    }
}

func assertEqual<T: Equatable>(_ lhs: T, _ rhs: T, _ message: String) throws {
    if lhs != rhs {
        throw TestFailure(description: "Assertion failed (\(lhs) != \(rhs)): \(message)")
    }
}

func runScannerTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubScannerTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }

    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    try "readme".write(to: tempRoot.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)

    let claudeSkill = tempRoot.appendingPathComponent("claude/session-to-obsidian", isDirectory: true)
    try fm.createDirectory(at: claudeSkill.appendingPathComponent("references", isDirectory: true), withIntermediateDirectories: true)
    try fm.createDirectory(at: claudeSkill.appendingPathComponent("scripts", isDirectory: true), withIntermediateDirectories: true)
    let md1 = """
    ---
    name: "session-to-obsidian"
    description: 'Save session to Obsidian'
    ---

    # Body Content
    Hello world.
    """
    try md1.write(to: claudeSkill.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)

    let larkSkill = tempRoot.appendingPathComponent("lark/lark-doc", isDirectory: true)
    try fm.createDirectory(at: larkSkill, withIntermediateDirectories: true)
    try "# Lark Doc\nBody".write(to: larkSkill.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)

    let emptyDir = tempRoot.appendingPathComponent("empty-group/not-a-skill", isDirectory: true)
    try fm.createDirectory(at: emptyDir, withIntermediateDirectories: true)

    let scanner = SkillScanner(rootURL: tempRoot)
    let result = try scanner.scan()

    try assertEqual(result.groups, ["claude", "lark"], "groups should match")
    try assertEqual(result.skills.count, 2, "skills count should be 2")

    let first = result.skills[0]
    try assertEqual(first.id, "claude/session-to-obsidian", "first skill id")
    try assertEqual(first.name, "session-to-obsidian", "first skill name")
    try assertEqual(first.description, "Save session to Obsidian", "first skill description")
    try assertEqual(first.auxiliaryEntries.map(\.name), ["references", "scripts"], "auxiliary entries")
    try assertTrue(first.markdownContent.contains("# Body Content"), "markdown body preserved")

    let second = result.skills[1]
    try assertEqual(second.id, "lark/lark-doc", "second skill id")
    try assertEqual(second.name, "lark-doc", "fallback name")
    try assertEqual(second.description, "", "empty description")

    print("PASS: runScannerTests")
}

func runSymlinkTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubSymlinkTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }

    let sourceDir = tempRoot.appendingPathComponent("my-skills/claude/demo-skill", isDirectory: true)
    let altSourceDir = tempRoot.appendingPathComponent("my-skills/codex/demo-skill", isDirectory: true)
    let agentDir = tempRoot.appendingPathComponent("agent/skills", isDirectory: true)

    try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
    try fm.createDirectory(at: altSourceDir, withIntermediateDirectories: true)
    try "# Demo".write(to: sourceDir.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)

    let manager = SymlinkManager()
    let target = AgentTarget(
        id: "codex",
        displayName: "Codex",
        shortLabel: "X",
        skillsDirectoryURL: agentDir,
        ignoredEntryNames: [".system"]
    )

    let skill = SkillItem(
        group: "claude",
        directoryName: "demo-skill",
        name: "demo-skill",
        description: "Demo",
        sourceURL: sourceDir.standardizedFileURL,
        skillMarkdownURL: sourceDir.appendingPathComponent("SKILL.md"),
        markdownContent: "# Demo",
        auxiliaryEntries: []
    )

    // 1. Enable & disable lifecycle
    try assertEqual(manager.status(for: skill, in: target), .notLinked, "initial notLinked")
    try manager.enable(skill, in: target)
    try assertEqual(manager.status(for: skill, in: target), .linked, "linked after enable")
    try manager.disable(skill, in: target)
    try assertEqual(manager.status(for: skill, in: target), .notLinked, "notLinked after disable")
    try assertTrue(fm.fileExists(atPath: sourceDir.path), "source directory intact")

    // 2. Conflict entity protection
    let conflictDir = agentDir.appendingPathComponent("demo-skill", isDirectory: true)
    try fm.createDirectory(at: conflictDir, withIntermediateDirectories: true)
    let marker = conflictDir.appendingPathComponent("important.txt")
    try "keep me".write(to: marker, atomically: true, encoding: .utf8)

    try assertEqual(manager.status(for: skill, in: target), .conflictEntity, "conflictEntity detected")

    let expectedLinkURL = manager.linkURL(for: skill, in: target)

    var threwConflict = false
    do {
        try manager.enable(skill, in: target)
    } catch let error as SymlinkError {
        threwConflict = (error == .conflictEntityExists(expectedLinkURL))
    }
    try assertTrue(threwConflict, "enable refuses to overwrite real directory")

    var threwRefuseDelete = false
    do {
        try manager.disable(skill, in: target)
    } catch let error as SymlinkError {
        threwRefuseDelete = (error == .refusingToDeleteNonSymlink(expectedLinkURL))
    }
    try assertTrue(threwRefuseDelete, "disable refuses to delete real directory")
    try assertTrue(fm.fileExists(atPath: marker.path), "real directory contents preserved")

    // Clean up conflictDir so we can test linkedElsewhere
    try fm.removeItem(at: conflictDir)

    // 3. linkedElsewhere detection & safe replacement
    let linkURL = agentDir.appendingPathComponent("demo-skill")
    try fm.createSymbolicLink(at: linkURL, withDestinationURL: altSourceDir)
    let elsewhereStatus = manager.status(for: skill, in: target)
    if case .linkedElsewhere = elsewhereStatus {
        // expected
    } else {
        throw TestFailure(description: "Expected linkedElsewhere, got \(elsewhereStatus)")
    }

    try manager.enable(skill, in: target, replaceExistingSymlink: true)
    try assertEqual(manager.status(for: skill, in: target), .linked, "linked after replacing symlink")

    // 4. .system ignored entry protection
    let systemSkill = SkillItem(
        group: "codex",
        directoryName: ".system",
        name: ".system",
        description: "System",
        sourceURL: sourceDir,
        skillMarkdownURL: sourceDir.appendingPathComponent("SKILL.md"),
        markdownContent: "",
        auxiliaryEntries: []
    )
    try assertEqual(manager.status(for: systemSkill, in: target), .notLinked, ".system ignored in status")

    var threwIgnored = false
    do {
        try manager.enable(systemSkill, in: target)
    } catch let error as SymlinkError {
        threwIgnored = (error == .ignoredTargetName(".system"))
    }
    try assertTrue(threwIgnored, ".system protected from enable")

    print("PASS: runSymlinkTests")
}

func runProjectTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubProjectTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }

    let sourceDir = tempRoot.appendingPathComponent("my-skills/lark/lark-doc", isDirectory: true)
    let projectDir = tempRoot.appendingPathComponent("repo", isDirectory: true)
    try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
    try fm.createDirectory(at: projectDir.appendingPathComponent(".git/info", isDirectory: true), withIntermediateDirectories: true)
    try "# Lark Doc".write(to: sourceDir.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
    try ".DS_Store\n".write(to: projectDir.appendingPathComponent(".git/info/exclude"), atomically: true, encoding: .utf8)

    // 1. ProjectStore persistence
    let storeFile = tempRoot.appendingPathComponent("projects.json")
    let store = ProjectStore(storageURL: storeFile)
    let project = ProjectItem(url: projectDir)
    try store.save([project])
    let loaded = store.load()
    try assertEqual(loaded, [project], "ProjectStore round-trip")

    // 2. Project mounting + .claude/skills compatibility symlink
    let manager = SymlinkManager()
    let skill = SkillItem(
        group: "lark",
        directoryName: "lark-doc",
        name: "lark-doc",
        description: "Lark Doc",
        sourceURL: sourceDir.standardizedFileURL,
        skillMarkdownURL: sourceDir.appendingPathComponent("SKILL.md"),
        markdownContent: "# Lark Doc",
        auxiliaryEntries: []
    )

    try assertEqual(manager.status(for: skill, in: project), .notLinked, "initial project status notLinked")
    try manager.enable(skill, in: project, ensureClaudeCompatLink: true)
    try assertEqual(manager.status(for: skill, in: project), .linked, "project skill linked")
    try assertTrue(manager.isClaudeCompatibilityLinked(in: project), ".claude/skills compat symlink created")

    // 3. Git exclude idempotency
    try assertTrue(!manager.isGitExcludeConfigured(in: project), "git exclude not yet configured")
    try manager.ensureGitExclude(in: project)
    try assertTrue(manager.isGitExcludeConfigured(in: project), "git exclude configured")
    try manager.ensureGitExclude(in: project)
    let excludeContent = try String(contentsOf: project.gitExcludeURL, encoding: .utf8)
    let occurrences = excludeContent.components(separatedBy: ".agents/skills").count - 1
    try assertEqual(occurrences, 1, "git exclude should not duplicate entries")
    try assertTrue(excludeContent.contains(".DS_Store"), "existing git exclude lines preserved")

    // 4. Disable project skill
    try manager.disable(skill, in: project)
    try assertEqual(manager.status(for: skill, in: project), .notLinked, "project skill unlinked")

    print("PASS: runProjectTests")
}

func runDirectoryWatcherTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubWatcherTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }

    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)

    let semaphore = DispatchSemaphore(value: 0)
    let watcher = DirectoryWatcher(debounceInterval: 0.1) {
        semaphore.signal()
    }
    watcher.watch(directories: [tempRoot])

    // Allow DispatchSource registration on background queue before mutating directory
    Thread.sleep(forTimeInterval: 0.1)
    try "trigger".write(to: tempRoot.appendingPathComponent("event.txt"), atomically: true, encoding: .utf8)

    let waitResult = semaphore.wait(timeout: .now() + 2.0)
    watcher.stop()
    try assertEqual(waitResult, .success, "DirectoryWatcher should fire on directory write")

    print("PASS: runDirectoryWatcherTests")
}

func runPluginConfigTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubPluginTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }

    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    let tomlURL = tempRoot.appendingPathComponent("config.toml")
    let jsonURL = tempRoot.appendingPathComponent("settings.json")

    let originalToml = """
    # Codex Config
    model = "gpt-5"

    [plugins."browser@openai-bundled"]
    enabled = true

    [plugins."figma@openai-api-curated"]
    enabled = false
    """
    try originalToml.write(to: tomlURL, atomically: true, encoding: .utf8)

    let originalJson = """
    {
      "alwaysThinkingEnabled" : false,
      "enabledPlugins" : {
        "figma@claude-plugins-official" : true
      }
    }
    """
    try originalJson.write(to: jsonURL, atomically: true, encoding: .utf8)

    let manager = PluginConfigManager(codexConfigURL: tomlURL, claudeSettingsURL: jsonURL)
    let plugins = manager.loadAllPlugins()
    try assertEqual(plugins.count, 3, "should load 2 codex + 1 claude plugins")

    let codexFigma = plugins.first { $0.provider == .codex && $0.pluginKey == "figma@openai-api-curated" }!
    try assertEqual(codexFigma.isEnabled, false, "codex figma initially false")
    try manager.setPluginEnabled(codexFigma, enabled: true)

    let updatedToml = try String(contentsOf: tomlURL, encoding: .utf8)
    try assertTrue(updatedToml.contains("# Codex Config"), "TOML comment preserved")
    try assertTrue(updatedToml.contains("model = \"gpt-5\""), "TOML unrelated key preserved")
    let reloadedCodex = try manager.loadCodexPlugins()
    try assertEqual(reloadedCodex.first(where: { $0.pluginKey == "figma@openai-api-curated" })?.isEnabled, true, "codex figma enabled")
    try assertEqual(reloadedCodex.first(where: { $0.pluginKey == "browser@openai-bundled" })?.isEnabled, true, "other codex plugin untouched")

    let claudeFigma = plugins.first { $0.provider == .claude && $0.pluginKey == "figma@claude-plugins-official" }!
    try manager.setPluginEnabled(claudeFigma, enabled: false)
    let reloadedClaude = try manager.loadClaudePlugins()
    try assertEqual(reloadedClaude.first?.isEnabled, false, "claude figma disabled")

    let jsonObj = try JSONSerialization.jsonObject(with: Data(contentsOf: jsonURL)) as? [String: Any]
    try assertEqual(jsonObj?["alwaysThinkingEnabled"] as? Bool, false, "other JSON keys preserved")

    print("PASS: runPluginConfigTests")
}

func runGitRepositoryTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubGitTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }

    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    let gitManager = GitRepositoryManager(repositoryURL: tempRoot)

    try assertEqual(gitManager.inspectStatus().isGitRepository, false, "not a git repo initially")
    try gitManager.initializeRepository()

    let configureIdentity = Process()
    configureIdentity.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    configureIdentity.arguments = ["-C", tempRoot.path, "config", "user.email", "test@example.com"]
    try configureIdentity.run()
    configureIdentity.waitUntilExit()

    let configureName = Process()
    configureName.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    configureName.arguments = ["-C", tempRoot.path, "config", "user.name", "Tester"]
    try configureName.run()
    configureName.waitUntilExit()

    try "# Skills".write(to: tempRoot.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
    let dirtySnapshot = gitManager.inspectStatus()
    try assertEqual(dirtySnapshot.isGitRepository, true, "git repo initialized")
    try assertEqual(dirtySnapshot.changedFiles.count, 1, "one untracked file")

    try gitManager.commitAll(message: "chore: initial commit")
    let cleanSnapshot = gitManager.inspectStatus()
    try assertEqual(cleanSnapshot.changedFiles.count, 0, "working tree clean after commit")
    try assertTrue(cleanSnapshot.lastCommitSummary?.contains("chore: initial commit") == true, "last commit recorded")

    print("PASS: runGitRepositoryTests")
}

func runOnboardingAndSettingsTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubOnboardingTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }
    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)

    // 1. AppSettingsStore default & custom override
    let suiteName = "SkillsHubTest.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let fakeHome = tempRoot.appendingPathComponent("home", isDirectory: true)
    let settings = AppSettingsStore(userDefaults: defaults, homeDirectory: fakeHome)
    try assertEqual(settings.skillsRootURL.path, fakeHome.appendingPathComponent("skills").path, "default skillsRootURL")

    let customRoot = tempRoot.appendingPathComponent("custom-skills", isDirectory: true)
    settings.skillsRootURL = customRoot
    try assertEqual(settings.skillsRootURL.path, customRoot.path, "custom skillsRootURL persisted")

    settings.resetSkillsRootToDefault()
    try assertEqual(settings.skillsRootURL.path, settings.defaultSkillsRootURL.path, "reset to default")

    // 2. Bootstrap starter repository
    let bootstrapRoot = tempRoot.appendingPathComponent("bootstrapped-skills", isDirectory: true)
    try SkillScanner.bootstrapDefaultRepository(at: bootstrapRoot)
    let scanResult = try SkillScanner(rootURL: bootstrapRoot).scan()
    try assertEqual(scanResult.groups, ["agents"], "bootstrap creates agents group")
    try assertEqual(scanResult.skills.count, 1, "bootstrap creates hello-skill")
    try assertEqual(scanResult.skills.first?.name, "hello-skill", "starter skill name")

    // 3. Local git clone test
    let originRepo = tempRoot.appendingPathComponent("origin-repo", isDirectory: true)
    try fm.createDirectory(at: originRepo, withIntermediateDirectories: true)
    let originGit = GitRepositoryManager(repositoryURL: originRepo)
    try originGit.initializeRepository()
    for args in [["config", "user.email", "t@example.com"], ["config", "user.name", "T"]] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", originRepo.path] + args
        try p.run()
        p.waitUntilExit()
    }
    try SkillScanner.bootstrapDefaultRepository(at: originRepo)
    try originGit.commitAll(message: "init")

    let clonedRepo = tempRoot.appendingPathComponent("cloned-skills", isDirectory: true)
    try GitRepositoryManager.cloneRepository(from: originRepo.path, to: clonedRepo)
    let clonedScan = try SkillScanner(rootURL: clonedRepo).scan()
    try assertEqual(clonedScan.skills.count, 1, "cloned repo contains starter skill")

    print("PASS: runOnboardingAndSettingsTests")
}

func runAgentTargetsAndSettingsTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubAgentTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }
    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)

    let fakeHome = tempRoot.appendingPathComponent("home", isDirectory: true)
    let targets = AgentTarget.defaultTargets(homeDirectory: fakeHome)
    try assertEqual(
        targets.map(\.id),
        ["claude", "codex", "pi", "agents", "opencode", "gemini", "copilot", "workbuddy", "qoder"],
        "defaultTargets should include 9 built-in agents"
    )
    try assertEqual(
        targets.first(where: { $0.id == "opencode" })?.skillsDirectoryURL.path,
        fakeHome.appendingPathComponent(".config/opencode/skills").path,
        "opencode skills path"
    )
    try assertEqual(
        targets.first(where: { $0.id == "gemini" })?.skillsDirectoryURL.path,
        fakeHome.appendingPathComponent(".gemini/skills").path,
        "gemini skills path"
    )
    try assertEqual(
        targets.first(where: { $0.id == "copilot" })?.skillsDirectoryURL.path,
        fakeHome.appendingPathComponent(".copilot/skills").path,
        "copilot skills path"
    )
    try assertEqual(
        targets.first(where: { $0.id == "workbuddy" })?.skillsDirectoryURL.path,
        fakeHome.appendingPathComponent(".workbuddy/skills").path,
        "workbuddy skills path"
    )
    try assertEqual(
        targets.first(where: { $0.id == "qoder" })?.skillsDirectoryURL.path,
        fakeHome.appendingPathComponent(".qoder/skills").path,
        "qoder skills path"
    )
    try assertEqual(
        targets.first(where: { $0.id == "codex" })?.ignoredEntryNames,
        Set([".system"]),
        "codex ignoredEntryNames"
    )

    let suiteName = "SkillsHubAgentTest.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let settings = AppSettingsStore(userDefaults: defaults, homeDirectory: fakeHome)
    try assertEqual(settings.enabledAgentTargets().count, 9, "all 9 agents enabled by default")

    settings.setAgentEnabled(false, id: "copilot")
    settings.setAgentEnabled(false, id: "gemini")
    try assertEqual(
        settings.enabledAgentTargets().map(\.id),
        ["claude", "codex", "pi", "agents", "opencode", "workbuddy", "qoder"],
        "disabled agents filtered out"
    )

    let customDir = tempRoot.appendingPathComponent("custom-agent/skills", isDirectory: true)
    let custom = settings.addCustomAgent(
        displayName: "Cursor",
        shortLabel: "Cursor",
        skillsDirectoryURL: customDir,
        ignoredEntryNames: [".keep"]
    )
    try assertEqual(custom.shortLabel, "Cu", "shortLabel truncated to 2 chars")
    try assertTrue(custom.isCustom, "custom flag set")
    try assertEqual(settings.allAgentTargets().count, 10, "custom agent appended to allAgentTargets")
    try assertEqual(settings.enabledAgentTargets().last?.id, custom.id, "custom agent enabled by default")

    // Verify symlink works for custom agent
    let skillDir = tempRoot.appendingPathComponent("skills/agents/demo", isDirectory: true)
    try fm.createDirectory(at: skillDir, withIntermediateDirectories: true)
    try "# Demo".write(to: skillDir.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
    let skill = SkillItem(
        group: "agents",
        directoryName: "demo",
        name: "demo",
        description: "",
        sourceURL: skillDir.standardizedFileURL,
        skillMarkdownURL: skillDir.appendingPathComponent("SKILL.md"),
        markdownContent: "# Demo",
        auxiliaryEntries: []
    )
    let symlinkManager = SymlinkManager()
    try symlinkManager.enable(skill, in: custom)
    try assertEqual(symlinkManager.status(for: skill, in: custom), .linked, "custom agent symlink enabled")

    settings.removeCustomAgent(id: custom.id)
    try assertEqual(settings.allAgentTargets().count, 9, "custom agent removed")

    print("PASS: runAgentTargetsAndSettingsTests")
}

func runSkillRegistryTests() throws {
    let fm = FileManager.default
    let tempRoot = fm.temporaryDirectory
        .appendingPathComponent("SkillsHubRegistryTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }
    try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)

    // 1. JSON decoding & formatting
    let sampleJSON = """
    {
      "skills": [
        {
          "source": "vercel-labs/skills",
          "skillId": "find-skills",
          "name": "find-skills",
          "installs": 4697432,
          "isOfficial": true
        },
        {
          "source": "example/repo",
          "skillId": "small-skill",
          "name": "small-skill",
          "installs": 842
        }
      ]
    }
    """.data(using: .utf8)!
    let decoded = try SkillRegistryService.decodeSkillsResponse(from: sampleJSON)
    try assertEqual(decoded.count, 2, "decoded registry skills count")
    try assertEqual(decoded[0].formattedInstalls, "4.7M", "millions formatting")
    try assertEqual(decoded[0].isOfficial, true, "official flag")
    try assertEqual(decoded[1].formattedInstalls, "842", "hundreds formatting")
    try assertEqual(decoded[1].isOfficial, false, "default official flag")

    // 2. Local git repository install into SSOT
    let fakeRepo = tempRoot.appendingPathComponent("remote-repo", isDirectory: true)
    let nestedSkill = fakeRepo.appendingPathComponent("skills/find-skills", isDirectory: true)
    try fm.createDirectory(at: nestedSkill.appendingPathComponent("scripts", isDirectory: true), withIntermediateDirectories: true)
    try """
    ---
    name: find-skills
    description: Find skills
    ---
    # Find Skills
    """.write(to: nestedSkill.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
    try "echo ok".write(to: nestedSkill.appendingPathComponent("scripts/run.sh"), atomically: true, encoding: .utf8)

    let git = GitRepositoryManager(repositoryURL: fakeRepo)
    try git.initializeRepository()
    for args in [["config", "user.email", "t@example.com"], ["config", "user.name", "T"]] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", fakeRepo.path] + args
        try p.run()
        p.waitUntilExit()
    }
    try git.commitAll(message: "init skill")

    let ssotRoot = tempRoot.appendingPathComponent("ssot-skills", isDirectory: true)
    try fm.createDirectory(at: ssotRoot, withIntermediateDirectories: true)

    let service = SkillRegistryService()
    let installedURL = try service.install(
        decoded[0],
        into: ssotRoot,
        group: "registry",
        cloneURLOverride: fakeRepo
    )
    try assertEqual(
        installedURL.path,
        ssotRoot.appendingPathComponent("registry/find-skills").path,
        "installed path in SSOT"
    )
    try assertTrue(fm.fileExists(atPath: installedURL.appendingPathComponent("SKILL.md").path), "SKILL.md copied")
    try assertTrue(fm.fileExists(atPath: installedURL.appendingPathComponent("scripts/run.sh").path), "auxiliary scripts copied")

    let scanResult = try SkillScanner(rootURL: ssotRoot).scan()
    try assertEqual(scanResult.skills.map(\.id), ["registry/find-skills"], "scanner discovers installed registry skill")

    print("PASS: runSkillRegistryTests")
}

do {
    try runScannerTests()
    try runSymlinkTests()
    try runProjectTests()
    try runDirectoryWatcherTests()
    try runPluginConfigTests()
    try runGitRepositoryTests()
    try runOnboardingAndSettingsTests()
    try runAgentTargetsAndSettingsTests()
    try runSkillRegistryTests()
    print("ALL TESTS PASSED")
} catch {
    fputs("TEST FAILED: \(error)\n", stderr)
    exit(1)
}
