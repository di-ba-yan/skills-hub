import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        List(selection: $store.selectedSidebarItem) {
            Section("全局仓库") {
                Label {
                    HStack {
                        Text("全部 Skills")
                        Spacer()
                        Text("\(store.skills.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "square.stack.3d.up")
                }
                .tag(SidebarSelection.all)

                Label {
                    HStack {
                        Text("技能市场")
                        Spacer()
                        if !store.registrySkills.isEmpty {
                            Text("\(store.registrySkills.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: "sparkles.rectangle.stack")
                }
                .tag(SidebarSelection.registry)

                ForEach(store.groups, id: \.self) { group in
                    Label {
                        HStack {
                            Text(group)
                            Spacer()
                            Text("\(store.skillCount(for: group))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "folder")
                    }
                    .tag(SidebarSelection.group(group))
                }
            }

            Section {
                if store.projects.isEmpty {
                    Text("拖拽文件夹到此处或点击 + 添加项目")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.projects) { project in
                        Label {
                            HStack {
                                Text(project.name)
                                    .lineLimit(1)
                                Spacer()
                                let count = store.mountedCount(for: project)
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: "hammer.circle")
                        }
                        .tag(SidebarSelection.project(project.id))
                        .contextMenu {
                            Button("在 Finder 中显示") {
                                store.revealInFinder(project.url)
                            }
                            Button("在终端打开") {
                                store.openInTerminal(project.url)
                            }
                            Divider()
                            Button("移除项目", role: .destructive) {
                                store.removeProject(project)
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("我的项目")
                    Spacer()
                    Button {
                        store.pickAndAddProject()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.plain)
                    .help("添加本地项目目录")
                }
            }

            Section("系统与同步") {
                Label {
                    HStack {
                        Text("插件开关")
                        Spacer()
                        Text("\(store.plugins.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "puzzlepiece.extension")
                }
                .tag(SidebarSelection.plugins)

                Label {
                    HStack {
                        Text("仓库 Git")
                        Spacer()
                        if !store.gitStatus.changedFiles.isEmpty {
                            Text("\(store.gitStatus.changedFiles.count)")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                } icon: {
                    Image(systemName: "arrow.triangle.branch")
                }
                .tag(SidebarSelection.gitStatus)

                Label {
                    HStack {
                        Text("环境与设置")
                        Spacer()
                        if !store.skillsRootExists {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                } icon: {
                    Image(systemName: "gearshape")
                }
                .tag(SidebarSelection.environment)
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Skills Hub")
        .dropDestination(for: URL.self) { urls, _ in
            var added = false
            for url in urls {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                    store.addProject(url: url)
                    added = true
                }
            }
            return added
        }
    }
}
