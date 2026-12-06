import SkillsHubCore
import SwiftUI

struct EnvironmentListView: View {
    @Bindable var store: SkillsStore
    @State private var isShowingAddAgentSheet = false

    var body: some View {
        List {
            Section("统一 Skill 源仓库") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(
                            store.skillsRootExists ? "已就绪" : "未找到目录",
                            systemImage: store.skillsRootExists ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                        )
                        .font(.headline)
                        .foregroundStyle(store.skillsRootExists ? .green : .orange)
                        Spacer()
                        Text("\(store.skills.count) 个 Skill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(store.skillsRootURL.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    HStack(spacing: 8) {
                        Button("更改目录") {
                            store.pickSkillsRootDirectory()
                        }
                        .controlSize(.small)

                        if store.skillsRootURL != store.defaultSkillsRootURL {
                            Button("恢复默认") {
                                store.resetSkillsRootToDefault()
                            }
                            .controlSize(.small)
                        }

                        if !store.skillsRootExists {
                            Button("创建默认仓库") {
                                store.bootstrapDefaultRepository()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                HStack(spacing: 8) {
                    Button("全部启用") {
                        store.enableAllAgents()
                    }
                    .controlSize(.small)

                    Button("仅启用已检测") {
                        store.enableOnlyDetectedAgents()
                    }
                    .controlSize(.small)

                    Spacer()

                    Button {
                        isShowingAddAgentSheet = true
                    } label: {
                        Label("添加自定义", systemImage: "plus")
                    }
                    .controlSize(.small)
                }
                .padding(.vertical, 2)

                ForEach(store.allAgentTargets) { target in
                    let exists = store.directoryExists(target.skillsDirectoryURL)
                    let isEnabled = store.isAgentEnabled(target)
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { isEnabled },
                            set: { store.setAgentEnabled($0, target: target) }
                        ))
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .help(isEnabled ? "在列表中隐藏 \(target.displayName)" : "在列表中显示 \(target.displayName)")

                        Image(systemName: exists ? "checkmark.circle.fill" : "circle.dashed")
                            .foregroundStyle(exists ? .green : .secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(target.shortLabel)
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))

                                Text(target.displayName)
                                    .font(.headline)
                                    .foregroundStyle(isEnabled ? .primary : .secondary)

                                if target.isCustom {
                                    Text("自定义")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            Text(target.skillsDirectoryURL.path)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        if exists {
                            Button("Finder") {
                                store.revealInFinder(target.skillsDirectoryURL)
                            }
                            .controlSize(.small)
                        } else {
                            Button("初始化") {
                                store.ensureAgentDirectoryExists(target)
                            }
                            .controlSize(.small)
                        }

                        if target.isCustom {
                            Button(role: .destructive) {
                                store.removeCustomAgent(target)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("删除自定义 Agent")
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("全局智能体目标目录（已启用 \(store.agentTargets.count)/\(store.allAgentTargets.count)）")
            }

            Section("官方插件配置文件") {
                configFileRow(title: "Codex (config.toml)", url: store.codexConfigURL)
                configFileRow(title: "Claude Code (settings.json)", url: store.claudeSettingsURL)
            }
        }
        .navigationTitle("环境与设置")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.reload()
                } label: {
                    Label("重新检测", systemImage: "arrow.clockwise")
                }
            }
        }
        .sheet(isPresented: $isShowingAddAgentSheet) {
            AddCustomAgentSheet(store: store)
        }
    }

    @ViewBuilder
    private func configFileRow(title: String, url: URL) -> some View {
        let exists = store.fileExists(url)
        HStack(spacing: 10) {
            Image(systemName: exists ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(exists ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(url.path)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if exists {
                Button("Finder") {
                    store.revealInFinder(url)
                }
                .controlSize(.small)
            } else {
                Text("未安装")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct EnvironmentDetailView: View {
    @Bindable var store: SkillsStore
    @State private var copiedPrompt = false

    private static let archivePromptText = """
    请帮我把本机散落在各 AI 智能体目录中的 Skills 归档到统一仓库 `~/skills/`，并原位替换为一级平铺软链接。请严格遵守以下规则：

    1. 扫描以下目录中的一级子目录（跳过已是软链接的条目）：
       - `~/.claude/skills`
       - `~/.codex/skills`（⚠️ 必须跳过 `.system` 系统内置目录，严禁移动或删除）
       - `~/.pi/agent/skills`
       - `~/.agents/skills`
       - `~/.config/opencode/skills`
       - `~/.gemini/skills`
       - `~/.copilot/skills`
       - `~/.workbuddy/skills`
       - `~/.qoder/skills`
    2. 对包含 `SKILL.md` 的实体目录，按来源或业务归类到 `~/skills/<group>/<skill_name>/`（例如 `claude/`、`codex/`、`lark/`、`agents/`）。
    3. 如果多个目录存在同名 Skill：先对比内容差异；内容一致则合并保留一份，内容不同则分别放在对应 `<group>/` 下（绝不互相覆盖）。
    4. 归档后，在原智能体目录创建指向 `~/skills/<group>/<skill_name>` 的软链接（`ln -s`），保证现有智能体立即可用。
    5. 先列出迁移计划并确认，执行完成后输出迁移结果汇总表。
    """

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("新机器开箱与环境说明")
                    .font(.title2.bold())

                Text("Skills Hub 采用无状态架构：所有启用状态直接由文件系统软链接决定，配置偏好仅保存源仓库路径与常用项目路径，可随时在多台 Mac 之间迁移。")
                    .foregroundStyle(.secondary)

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text("快速初始化")
                        .font(.headline)

                    HStack(spacing: 10) {
                        Button {
                            store.bootstrapDefaultRepository()
                        } label: {
                            Label("创建默认仓库（含示例）", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.skillsRootExists)

                        Button {
                            store.pickSkillsRootDirectory()
                        } label: {
                            Label("选择已有源目录", systemImage: "folder")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            store.isShowingCloneSheet = true
                        } label: {
                            Label("从 Git 克隆", systemImage: "arrow.down.circle")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("旧 Skill 手工归档与多机迁移操作说明")
                        .font(.headline)
                    Text("1. 统一仓库目录结构为 ~/skills/<group>/<skill_name>/SKILL.md（其中 <group> 可按 claude、codex、lark 等自行分类）。")
                    Text("2. 若此前已在 ~/.claude/skills、~/.codex/skills 等目录中存在实体 Skill 文件夹，请先将其移动到 ~/skills/<group>/ 下（注意保留 ~/.codex/skills/.system/），再在 Skills Hub 中打开对应智能体开关即可生成软链接。")
                    Text("3. 若切换开关时提示「实体目录冲突」，说明目标位置仍保留有未迁移的实体文件夹（App 不会自动删除），请点击「在 Finder 中打开」核对并移走后再启用。")
                    Text("4. 多机同步：可将 ~/skills/ 托管到私有 Git 仓库；在新 Mac 上点击「从 Git 克隆」拉取仓库即可恢复。")
                }
                .font(.callout)
                .foregroundStyle(.secondary)

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("借助 AI Agent 自动归档（推荐 Prompt）")
                            .font(.headline)
                        Spacer()
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Self.archivePromptText, forType: .string)
                            copiedPrompt = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                copiedPrompt = false
                            }
                        } label: {
                            Label(copiedPrompt ? "已复制 Prompt" : "复制 Prompt", systemImage: copiedPrompt ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Text("可将下方 Prompt 直接发送给 Claude Code / Codex / Antigravity，让智能体安全完成扫描、分类归档与软链接替换：")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(Self.archivePromptText)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
                        )
                }
            }
            .padding(24)
        }
        .navigationTitle("环境说明")
    }
}

struct CloneRepositorySheet: View {
    @Bindable var store: SkillsStore
    @State private var remoteURL: String = ""
    @State private var destinationPath: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("从 Git 仓库克隆 Skills")
                .font(.title3.bold())

            VStack(alignment: .leading, spacing: 6) {
                Text("Git 仓库地址")
                    .font(.caption.weight(.medium))
                TextField("例如：git@github.com:yourname/my-skills.git", text: $remoteURL)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("本地保存路径")
                    .font(.caption.weight(.medium))
                TextField(store.defaultSkillsRootURL.path, text: $destinationPath)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("取消") {
                    store.isShowingCloneSheet = false
                }
                Button("开始克隆") {
                    let targetPath = destinationPath.trimmingCharacters(in: .whitespacesAndNewlines)
                    let targetURL = targetPath.isEmpty
                        ? store.defaultSkillsRootURL
                        : URL(fileURLWithPath: targetPath, isDirectory: true)
                    store.cloneSkillsRepository(from: remoteURL, to: targetURL)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isGitBusy || remoteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear {
            if destinationPath.isEmpty {
                destinationPath = store.skillsRootURL.path
            }
        }
    }
}

struct AddCustomAgentSheet: View {
    @Bindable var store: SkillsStore
    @Environment(\.dismiss) private var dismiss

    @State private var displayName = ""
    @State private var shortLabel = ""
    @State private var directoryPath = ""
    @State private var ignoredEntriesText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("添加自定义 Agent 目标")
                .font(.title3.bold())

            Text("填写自定义 AI 编程智能体的名称、紧凑徽章缩写（1~2 个字符）及其全局 skills 目录路径。")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("名称")
                    .font(.caption.weight(.semibold))
                TextField("例如：Cursor", text: $displayName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("缩写徽章（最多 2 个字符）")
                    .font(.caption.weight(.semibold))
                TextField("例如：Cu", text: $shortLabel)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: shortLabel) { _, newValue in
                        if newValue.count > 2 {
                            shortLabel = String(newValue.prefix(2))
                        }
                    }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Skills 目录路径")
                    .font(.caption.weight(.semibold))
                HStack(spacing: 8) {
                    TextField("例如：~/.cursor/skills", text: $directoryPath)
                        .textFieldStyle(.roundedBorder)
                    Button("选择…") {
                        if let picked = store.pickCustomAgentDirectory() {
                            directoryPath = picked.path
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("忽略条目名称（可选，逗号分隔）")
                    .font(.caption.weight(.semibold))
                TextField("例如：.system", text: $ignoredEntriesText)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                Button("添加") {
                    let expandedPath = NSString(string: directoryPath.trimmingCharacters(in: .whitespacesAndNewlines)).expandingTildeInPath
                    let ignored = Set(
                        ignoredEntriesText
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                    )
                    store.addCustomAgent(
                        displayName: displayName,
                        shortLabel: shortLabel,
                        skillsDirectoryURL: URL(fileURLWithPath: expandedPath, isDirectory: true),
                        ignoredEntryNames: ignored
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || shortLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || directoryPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
