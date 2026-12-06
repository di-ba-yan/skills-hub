import SkillsHubCore
import SwiftUI

struct SkillDetailView: View {
    @Bindable var store: SkillsStore
    @State private var showRawMarkdown = false

    var body: some View {
        if let skill = store.selectedSkill {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection(for: skill)
                    Divider()
                    if let project = store.selectedProject {
                        projectControlSection(for: skill, project: project)
                    } else {
                        agentControlSection(for: skill)
                        Divider()
                        mountToProjectsSection(for: skill)
                    }
                    if !skill.auxiliaryEntries.isEmpty {
                        Divider()
                        auxiliarySection(for: skill)
                    }
                    Divider()
                    markdownSection(for: skill)
                }
                .padding(20)
            }
            .navigationTitle(skill.name)
        } else {
            ContentUnavailableView(
                "请选择一个 Skill",
                systemImage: "sidebar.right",
                description: Text("从中间列表选择 Skill 以管理软链接与预览文档")
            )
        }
    }

    @ViewBuilder
    private func headerSection(for skill: SkillItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(skill.name)
                    .font(.title2.bold())
                Text(skill.group)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
                Spacer()
                Button {
                    store.revealInFinder(skill.sourceURL)
                } label: {
                    Label("在 Finder 中显示", systemImage: "folder")
                }
                Button {
                    store.openInTerminal(skill.sourceURL)
                } label: {
                    Label("在终端打开", systemImage: "terminal")
                }
            }

            Text(skill.sourceURL.path)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            if !skill.description.isEmpty {
                Text(skill.description)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func agentControlSection(for skill: SkillItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("全局智能体软链接")
                .font(.headline)

            VStack(spacing: 8) {
                ForEach(store.agentTargets) { target in
                    let status = store.status(for: skill, target: target)
                    let targetLinkURL = store.linkURL(for: skill, target: target)

                    linkRow(
                        title: target.displayName,
                        path: targetLinkURL.path,
                        status: status,
                        linkURL: targetLinkURL,
                        onToggle: { newValue in
                            store.setEnabled(newValue, skill: skill, target: target)
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func mountToProjectsSection(for skill: SkillItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("挂载到项目（.agents/skills）")
                    .font(.headline)
                Spacer()
                Button {
                    store.pickProjectAndMount(skill: skill)
                } label: {
                    Label("选择项目目录挂载…", systemImage: "folder.badge.plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if store.projects.isEmpty {
                Text("尚未添加常用项目。可点击右上角「选择项目目录挂载…」，或在左侧「我的项目」中添加项目。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(store.projects) { project in
                        let status = store.projectStatus(for: skill, project: project)
                        let targetLinkURL = store.projectLinkURL(for: skill, project: project)

                        linkRow(
                            title: project.name,
                            path: targetLinkURL.path,
                            status: status,
                            linkURL: targetLinkURL,
                            onToggle: { newValue in
                                store.setProjectEnabled(newValue, skill: skill, project: project)
                            }
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func projectControlSection(for skill: SkillItem, project: ProjectItem) -> some View {
        let status = store.projectStatus(for: skill, project: project)
        let targetLinkURL = store.projectLinkURL(for: skill, project: project)

        VStack(alignment: .leading, spacing: 10) {
            Text("项目挂载：\(project.name)")
                .font(.headline)

            linkRow(
                title: "挂载到当前项目（.agents/skills）",
                path: targetLinkURL.path,
                status: status,
                linkURL: targetLinkURL,
                onToggle: { newValue in
                    store.setProjectEnabled(newValue, skill: skill, project: project)
                }
            )

            HStack(spacing: 12) {
                if store.isClaudeCompatibilityLinked(in: project) {
                    Label(".claude/skills → ../.agents/skills 已就绪", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Label("首次挂载时将自动补齐 .claude/skills 兼容软链", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if project.hasGitRepository && !store.isGitExcludeConfigured(in: project) {
                    Button("写入 .git/info/exclude") {
                        store.configureGitExclude(for: project)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private func linkRow(
        title: String,
        path: String,
        status: SymlinkStatus,
        linkURL: URL,
        onToggle: @escaping (Bool) -> Void
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.body.weight(.medium))
                    statusPill(for: status)
                }
                Text(path)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if status.hasWarning {
                Button("在 Finder 中打开") {
                    store.revealInFinder(linkURL)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Toggle("", isOn: Binding(
                get: { status.isLinkedToSource },
                set: { newValue in
                    MainActor.assumeIsolated {
                        onToggle(newValue)
                    }
                }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .disabled(status == .conflictEntity)
        }
        .padding(10)
        .background(
            status.hasWarning ? Color.orange.opacity(0.08) : Color.secondary.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(status.hasWarning ? Color.orange.opacity(0.4) : Color.clear, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func statusPill(for status: SymlinkStatus) -> some View {
        switch status {
        case .linked:
            Text("已链接")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.green.opacity(0.15), in: Capsule())
                .foregroundStyle(.green)
        case .linkedElsewhere:
            Text("指向其他版本")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.orange.opacity(0.2), in: Capsule())
                .foregroundStyle(.orange)
        case .conflictEntity:
            Text("实体目录冲突")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.orange.opacity(0.2), in: Capsule())
                .foregroundStyle(.orange)
        case .notLinked:
            Text("未启用")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func auxiliarySection(for skill: SkillItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("附属文件与目录")
                .font(.headline)

            HStack(spacing: 8) {
                ForEach(skill.auxiliaryEntries) { entry in
                    Button {
                        store.revealInFinder(entry.url)
                    } label: {
                        Label(entry.name, systemImage: entry.isDirectory ? "folder" : "doc.text")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private func markdownSection(for skill: SkillItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SKILL.md 预览")
                    .font(.headline)
                Spacer()
                Picker("", selection: $showRawMarkdown) {
                    Text("渲染预览").tag(false)
                    Text("源码").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }

            if showRawMarkdown {
                Text(skill.markdownContent.isEmpty ? "(正文为空)" : skill.markdownContent)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            } else {
                MarkdownPreviewView(markdown: skill.markdownContent)
                    .padding(14)
                    .background(Color.secondary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
