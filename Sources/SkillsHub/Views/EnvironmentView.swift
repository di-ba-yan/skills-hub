import SkillsHubCore
import SwiftUI

struct EnvironmentListView: View {
    @Bindable var store: SkillsStore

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

            Section("全局智能体目标目录") {
                ForEach(store.agentTargets) { target in
                    let exists = store.directoryExists(target.skillsDirectoryURL)
                    HStack(spacing: 10) {
                        Image(systemName: exists ? "checkmark.circle.fill" : "circle.dashed")
                            .foregroundStyle(exists ? .green : .secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(target.displayName)
                                .font(.headline)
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
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("官方插件配置文件") {
                configFileRow(title: "Codex (config.toml)", url: store.codexConfigURL)
                configFileRow(title: "Claude Code (settings.json)", url: store.claudeSettingsURL)
            }

            Section {
                if store.scatteredSkills.isEmpty {
                    Text("未检测到散落的未归档实体 Skill 目录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.scatteredSkills) { candidate in
                        HStack(spacing: 10) {
                            Image(systemName: candidate.alreadyExistsInSuggestedGroup ? "exclamationmark.triangle.fill" : "tray.and.arrow.down")
                                .foregroundStyle(candidate.alreadyExistsInSuggestedGroup ? .orange : .accentColor)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(candidate.directoryName)
                                        .font(.headline)
                                    Text("来自 \(candidate.agentTarget.displayName)")
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(.quaternary, in: Capsule())
                                }
                                Text("将归档至 \(candidate.suggestedGroup)/\(candidate.directoryName) 并原位替换为软链")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if candidate.alreadyExistsInSuggestedGroup {
                                Button("Finder") {
                                    store.revealInFinder(candidate.sourceEntityURL)
                                }
                                .controlSize(.small)
                            } else {
                                Button("一键纳管") {
                                    store.adoptScatteredSkill(candidate)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            } header: {
                HStack {
                    Text("待纳管散落 Skill（\(store.scatteredSkills.count)）")
                    Spacer()
                    let adoptableCount = store.scatteredSkills.filter { !$0.alreadyExistsInSuggestedGroup }.count
                    if adoptableCount > 0 {
                        Button("全部纳管 (\(adoptableCount))") {
                            store.adoptAllNonConflictingScatteredSkills()
                        }
                        .controlSize(.small)
                    }
                }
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
                    Text("迁移建议")
                        .font(.headline)
                    Text("1. 将 ~/my-skills/ 托管到私有 Git 仓库（可在「仓库 Git」页面一键 Commit / Push）。")
                    Text("2. 换新 Mac 后，点击「从 Git 克隆」拉取仓库，即可直接恢复全部 Skill 与分类结构。")
                    Text("3. 未安装的 Agent 目录可在左侧列表点击「初始化」，或在启用首个 Skill 时自动创建。")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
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
