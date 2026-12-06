import SkillsHubCore
import SwiftUI

struct SkillRegistryListView: View {
    @Bindable var store: SkillsStore
    @State private var searchDebounceTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            leaderboardBar
            Divider()

            List(store.registrySkills, selection: $store.selectedRegistrySkillID) { item in
                RegistrySkillRowView(item: item, store: store)
                    .tag(item.id)
            }
        }
        .searchable(text: $store.registrySearchText, placement: .toolbar, prompt: "搜索 skills.sh 技能或仓库")
        .navigationTitle("Skill Registry")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.loadRegistrySkills(force: true)
                } label: {
                    Label("刷新榜单", systemImage: "arrow.clockwise")
                }
                .disabled(store.isLoadingRegistry)
            }
        }
        .onAppear {
            if store.registrySkills.isEmpty && !store.isLoadingRegistry {
                store.loadRegistrySkills()
            }
        }
        .onChange(of: store.registryLeaderboard) { _, _ in
            store.loadRegistrySkills(force: true)
        }
        .onChange(of: store.registrySearchText) { _, newValue in
            searchDebounceTask?.cancel()
            searchDebounceTask = Task {
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    store.loadRegistrySkills(force: true)
                }
            }
        }
        .onChange(of: store.selectedRegistrySkillID) { _, _ in
            if let item = store.selectedRegistrySkill {
                store.loadRegistryPreview(for: item)
            }
        }
        .sheet(item: $store.pendingInstallRegistrySkill) { item in
            InstallRegistrySkillSheet(item: item, store: store)
        }
        .overlay {
            if store.isLoadingRegistry && store.registrySkills.isEmpty {
                ProgressView("正在加载 Skill Registry…")
            } else if let error = store.registryErrorMessage, store.registrySkills.isEmpty {
                ContentUnavailableView {
                    Label("加载技能市场失败", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("重试") {
                        store.loadRegistrySkills(force: true)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if store.registrySkills.isEmpty {
                ContentUnavailableView(
                    "未找到匹配的 Skill",
                    systemImage: "magnifyingglass",
                    description: Text("请尝试更换搜索关键词或切换榜单")
                )
            }
        }
    }

    private var leaderboardBar: some View {
        HStack(spacing: 8) {
            ForEach(RegistryLeaderboard.allCases) { board in
                let isSelected = store.registryLeaderboard == board
                Button {
                    store.registryLeaderboard = board
                } label: {
                    Label(board.title, systemImage: board.systemImage)
                        .font(.caption.weight(isSelected ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? Color.accentColor.opacity(0.16) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7)
                        )
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if store.isLoadingRegistry {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

private struct RegistrySkillRowView: View {
    let item: RegistrySkillItem
    let store: SkillsStore

    var body: some View {
        let localMatch = store.localSkill(matching: item)
        let isInstalling = store.installingRegistrySkillIDs.contains(item.id)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(item.name)
                        .font(.headline)
                        .lineLimit(1)

                    if item.isOfficial {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.blue)
                            .help("官方认证")
                    }
                }

                Label(item.source, systemImage: "link")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text(item.formattedInstalls)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Text("installs")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if isInstalling {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 56)
            } else if let localMatch {
                Button("已入库") {
                    store.jumpToLocalSkill(localMatch)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("已在本地仓库 \(localMatch.group)/\(localMatch.directoryName) 中，点击查看")
            } else {
                Button("Install") {
                    store.pendingInstallRegistrySkill = item
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
    }
}

struct SkillRegistryDetailView: View {
    @Bindable var store: SkillsStore
    @Environment(\.openURL) private var openURL
    @State private var showRawMarkdown = false

    var body: some View {
        if let item = store.selectedRegistrySkill {
            let localMatch = store.localSkill(matching: item)
            let isInstalling = store.installingRegistrySkillIDs.contains(item.id)
            let isLoadingPreview = store.loadingRegistryPreviewIDs.contains(item.id)
            let markdown = store.registryPreviewMarkdown[item.id]

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(item.name)
                                .font(.title2.bold())

                            if item.isOfficial {
                                Label("Official", systemImage: "checkmark.seal.fill")
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.blue.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.blue)
                            }

                            Spacer()

                            if let githubURL = item.githubURL {
                                Button {
                                    openURL(githubURL)
                                } label: {
                                    Label("GitHub", systemImage: "arrow.up.right.square")
                                }
                            }

                            if isInstalling {
                                ProgressView()
                                    .controlSize(.small)
                            } else if let localMatch {
                                Button {
                                    store.jumpToLocalSkill(localMatch)
                                } label: {
                                    Label("在本地管理", systemImage: "checkmark.circle.fill")
                                }
                                .buttonStyle(.borderedProminent)
                            } else {
                                Button {
                                    store.pendingInstallRegistrySkill = item
                                } label: {
                                    Label("安装到仓库", systemImage: "square.and.arrow.down")
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }

                        HStack(spacing: 14) {
                            Label(item.source, systemImage: "link")
                            Label("\(item.formattedInstalls) installs", systemImage: "arrow.down.circle")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("SKILL.md 预览")
                                .font(.headline)
                            Spacer()
                            if markdown != nil {
                                Picker("", selection: $showRawMarkdown) {
                                    Text("渲染预览").tag(false)
                                    Text("源码").tag(true)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 150)
                            }
                        }

                        if isLoadingPreview {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("正在从 GitHub 获取 SKILL.md…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 12)
                        } else if let markdown {
                            if showRawMarkdown {
                                Text(markdown)
                                    .font(.system(.callout, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(.quaternary)
                                    )
                            } else {
                                MarkdownPreviewView(markdown: markdown)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("暂未自动匹配到远端 SKILL.md 预览路径。")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                Text("仓库可能采用自定义子目录结构；点击右上角「安装到仓库」将通过 git 浅克隆自动定位并入库。")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle(item.name)
            .onAppear {
                store.loadRegistryPreview(for: item)
            }
        } else {
            ContentUnavailableView(
                "选择一个技能",
                systemImage: "square.and.arrow.down.on.square",
                description: Text("从中间榜单选择 Skill 以预览文档并安装到本地仓库")
            )
        }
    }
}

private struct InstallRegistrySkillSheet: View {
    let item: RegistrySkillItem
    @Bindable var store: SkillsStore
    @Environment(\.dismiss) private var dismiss

    @State private var groupName: String = "registry"
    @State private var selectedTargetIDs: Set<AgentTarget.ID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("安装 \(item.name)")
                .font(.title3.bold())

            Text("将通过 Git 浅克隆从 `\(item.source)` 拉取并入库至 `\(store.skillsRootURL.path)/<分组>/\(item.skillId)`。")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("目标分组")
                    .font(.caption.weight(.semibold))
                TextField("例如：registry 或 agents", text: $groupName)
                    .textFieldStyle(.roundedBorder)

                if !store.groups.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(store.groups, id: \.self) { existingGroup in
                                Button(existingGroup) {
                                    groupName = existingGroup
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                    }
                }
            }

            if !store.agentTargets.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("安装后立即软链启用到（可选）")
                        .font(.caption.weight(.semibold))

                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(store.agentTargets) { target in
                            Toggle(target.displayName, isOn: Binding(
                                get: { selectedTargetIDs.contains(target.id) },
                                set: { enabled in
                                    if enabled {
                                        selectedTargetIDs.insert(target.id)
                                    } else {
                                        selectedTargetIDs.remove(target.id)
                                    }
                                }
                            ))
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                Button("开始安装") {
                    let chosenTargets = store.agentTargets.filter { selectedTargetIDs.contains($0.id) }
                    store.installRegistrySkill(item, intoGroup: groupName, enableForTargets: chosenTargets)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            if store.groups.contains("agents") && groupName == "registry" {
                groupName = "agents"
            }
        }
    }
}
