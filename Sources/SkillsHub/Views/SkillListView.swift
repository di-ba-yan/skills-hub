import SkillsHubCore
import SwiftUI

struct SkillListView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        let skills = store.filteredSkills
        let activeProject = store.selectedProject

        VStack(spacing: 0) {
            if let project = activeProject {
                ProjectToolbarBanner(project: project, store: store)
                Divider()
            }

            List(skills, selection: $store.selectedSkillID) { skill in
                SkillRowView(skill: skill, project: activeProject, store: store)
                    .tag(skill.id)
            }
        }
        .searchable(text: $store.searchText, placement: .toolbar, prompt: "搜索名称、分类或描述")
        .navigationTitle(store.navigationTitle)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let project = activeProject {
                    Menu {
                        Section("挂载到 \(project.name)") {
                            Button("挂载当前列表全部 (\(skills.count))") {
                                store.batchSetProjectEnabled(true, skills: skills, project: project)
                            }
                            ForEach(store.groups, id: \.self) { group in
                                Button("整组挂载：\(group)") {
                                    let groupSkills = store.skills.filter { $0.group == group }
                                    store.batchSetProjectEnabled(true, skills: groupSkills, project: project)
                                }
                            }
                        }
                        Section("卸载") {
                            Button("卸载当前列表全部") {
                                store.batchSetProjectEnabled(false, skills: skills, project: project)
                            }
                        }
                    } label: {
                        Label("项目批量挂载", systemImage: "checklist")
                    }
                    .disabled(skills.isEmpty)
                } else {
                    Menu {
                        Section("批量启用当前列表") {
                            ForEach(store.agentTargets) { target in
                                Button("全部启用 → \(target.displayName)") {
                                    store.batchSetEnabled(true, for: target)
                                }
                            }
                        }
                        Section("批量关闭当前列表") {
                            ForEach(store.agentTargets) { target in
                                Button("全部关闭 → \(target.displayName)") {
                                    store.batchSetEnabled(false, for: target)
                                }
                            }
                        }
                    } label: {
                        Label("批量操作", systemImage: "checklist")
                    }
                    .disabled(skills.isEmpty)
                }

                Button {
                    store.reload()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .help("重新扫描 ~/skills/ 与软链接状态")
            }
        }
        .overlay {
            if !store.skillsRootExists {
                ContentUnavailableView {
                    Label("欢迎使用 Skills Hub", systemImage: "folder.badge.plus")
                } description: {
                    Text("未检测到统一 Skill 源目录：\(store.skillsRootURL.path)\n新机器首次使用可一键创建示例仓库、关联已有目录或从 Git 克隆。")
                } actions: {
                    HStack(spacing: 10) {
                        Button("创建默认仓库") {
                            store.bootstrapDefaultRepository()
                        }
                        .buttonStyle(.borderedProminent)

                        Button("选择已有目录") {
                            store.pickSkillsRootDirectory()
                        }

                        Button("从 Git 克隆") {
                            store.isShowingCloneSheet = true
                        }
                    }
                }
            } else if skills.isEmpty {
                ContentUnavailableView(
                    "未找到匹配的 Skill",
                    systemImage: "magnifyingglass",
                    description: Text(store.searchText.isEmpty ? "当前分类下暂无包含 SKILL.md 的目录" : "请尝试调整搜索关键词")
                )
            }
        }
    }
}

private struct ProjectToolbarBanner: View {
    let project: ProjectItem
    let store: SkillsStore

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(project.path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if project.hasGitRepository {
                if store.isGitExcludeConfigured(in: project) {
                    Label("Git exclude 已保护", systemImage: "checkmark.shield.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Button {
                        store.configureGitExclude(for: project)
                    } label: {
                        Label("写入 .git/info/exclude", systemImage: "shield")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

private struct SkillRowView: View {
    let skill: SkillItem
    let project: ProjectItem?
    let store: SkillsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(skill.name)
                    .font(.headline)
                    .lineLimit(1)

                Text(skill.group)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
                    .foregroundStyle(.secondary)

                Spacer()

                if let project {
                    let status = store.projectStatus(for: skill, project: project)
                    Button {
                        store.toggleProject(skill: skill, project: project)
                    } label: {
                        Text(projectBadgeText(for: status))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(badgeBackground(for: status), in: Capsule())
                            .foregroundStyle(badgeForeground(for: status))
                    }
                    .buttonStyle(.plain)
                    .help(status.statusText)
                } else {
                    let display = badgeDisplay(for: skill)
                    HStack(spacing: 4) {
                        ForEach(display.visible, id: \.id) { target in
                            let status = store.status(for: skill, target: target)
                            Button {
                                store.toggle(skill: skill, target: target)
                            } label: {
                                Text(target.shortLabel)
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .padding(.horizontal, target.shortLabel.count > 1 ? 4 : 0)
                                    .frame(minWidth: 20, minHeight: 20, maxHeight: 20)
                                    .background(badgeBackground(for: status), in: RoundedRectangle(cornerRadius: 5))
                                    .foregroundStyle(badgeForeground(for: status))
                            }
                            .buttonStyle(.plain)
                            .help("\(target.displayName)：\(status.statusText)")
                        }

                        if !display.overflow.isEmpty {
                            Text("+\(display.overflow.count)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 5)
                                .frame(minWidth: 22, minHeight: 20, maxHeight: 20)
                                .background(overflowBackground(for: skill, targets: display.overflow), in: RoundedRectangle(cornerRadius: 5))
                                .foregroundStyle(overflowForeground(for: skill, targets: display.overflow))
                                .help(overflowHelpText(for: skill, targets: display.overflow))
                        }
                    }
                }
            }

            if !skill.description.isEmpty {
                Text(skill.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }

    private func badgeDisplay(for skill: SkillItem) -> (visible: [AgentTarget], overflow: [AgentTarget]) {
        let targets = store.agentTargets
        let maxInlineCount = 6
        guard targets.count > maxInlineCount else {
            return (targets, [])
        }
        let limit = 5
        let activeTargets = targets.filter { store.status(for: skill, target: $0) != .notLinked }
        let inactiveTargets = targets.filter { store.status(for: skill, target: $0) == .notLinked }
        let prioritized = activeTargets + inactiveTargets
        return (Array(prioritized.prefix(limit)), Array(prioritized.dropFirst(limit)))
    }

    private func hasWarningStatus(_ statuses: [SymlinkStatus]) -> Bool {
        statuses.contains { status in
            switch status {
            case .conflictEntity, .linkedElsewhere:
                return true
            case .linked, .notLinked:
                return false
            }
        }
    }

    private func overflowBackground(for skill: SkillItem, targets: [AgentTarget]) -> Color {
        let statuses = targets.map { store.status(for: skill, target: $0) }
        if hasWarningStatus(statuses) {
            return .orange.opacity(0.25)
        }
        if statuses.contains(where: { $0.isLinkedToSource }) {
            return .accentColor.opacity(0.2)
        }
        return .secondary.opacity(0.14)
    }

    private func overflowForeground(for skill: SkillItem, targets: [AgentTarget]) -> Color {
        let statuses = targets.map { store.status(for: skill, target: $0) }
        if hasWarningStatus(statuses) {
            return .orange
        }
        if statuses.contains(where: { $0.isLinkedToSource }) {
            return .accentColor
        }
        return .secondary
    }

    private func overflowHelpText(for skill: SkillItem, targets: [AgentTarget]) -> String {
        targets
            .map { "\($0.displayName)：\(store.status(for: skill, target: $0).statusText)" }
            .joined(separator: "\n")
    }

    private func projectBadgeText(for status: SymlinkStatus) -> String {
        switch status {
        case .linked:
            return "已挂载"
        case .linkedElsewhere:
            return "他源链接"
        case .conflictEntity:
            return "冲突"
        case .notLinked:
            return "未挂载"
        }
    }

    private func badgeBackground(for status: SymlinkStatus) -> Color {
        switch status {
        case .linked:
            return .accentColor
        case .linkedElsewhere, .conflictEntity:
            return .orange.opacity(0.25)
        case .notLinked:
            return .secondary.opacity(0.14)
        }
    }

    private func badgeForeground(for status: SymlinkStatus) -> Color {
        switch status {
        case .linked:
            return .white
        case .linkedElsewhere, .conflictEntity:
            return .orange
        case .notLinked:
            return .secondary
        }
    }
}
