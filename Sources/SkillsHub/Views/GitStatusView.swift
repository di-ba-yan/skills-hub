import SkillsHubCore
import SwiftUI

struct GitChangesListView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        let snapshot = store.gitStatus

        Group {
            if !snapshot.isGitRepository {
                ContentUnavailableView {
                    Label("尚未初始化 Git 仓库", systemImage: "arrow.triangle.branch")
                } description: {
                    Text("~/.my-skills/ 当前不是 Git 仓库")
                } actions: {
                    Button("初始化 Git 仓库 (git init)") {
                        store.initializeGitRepository()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isGitBusy)
                }
            } else if snapshot.changedFiles.isEmpty {
                ContentUnavailableView(
                    "工作区干净",
                    systemImage: "checkmark.circle",
                    description: Text("当前分支 \(snapshot.branch ?? "HEAD") 没有未提交的变更")
                )
            } else {
                List(snapshot.changedFiles) { file in
                    HStack(spacing: 10) {
                        Text(file.statusCode)
                            .font(.caption.monospaced().bold())
                            .frame(width: 26)
                            .padding(.vertical, 2)
                            .background(.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.orange)

                        Text(file.path)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        }
        .navigationTitle("仓库 Git")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.refreshGitStatus()
                } label: {
                    Label("刷新 Git 状态", systemImage: "arrow.clockwise")
                }
            }
        }
    }
}

struct GitActionsDetailView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        let snapshot = store.gitStatus

        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("~/.my-skills/ 仓库状态")
                    .font(.title2.bold())

                if snapshot.isGitRepository {
                    HStack(spacing: 12) {
                        Label(snapshot.branch ?? "HEAD", systemImage: "arrow.triangle.branch")
                            .font(.subheadline.monospaced())
                        Label(
                            snapshot.hasRemote ? "已配置 Remote" : "未配置 Remote",
                            systemImage: snapshot.hasRemote ? "icloud" : "icloud.slash"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    if let lastCommit = snapshot.lastCommitSummary {
                        Text("最近提交：\(lastCommit)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("尚未初始化 Git 仓库")
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            if snapshot.isGitRepository {
                VStack(alignment: .leading, spacing: 12) {
                    Text("提交与推送")
                        .font(.headline)

                    TextField("输入 Commit Message（例如：chore: update lark skills）", text: $store.commitMessage)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 10) {
                        Button {
                            store.commitAllChanges()
                        } label: {
                            Label("全部暂存并 Commit", systemImage: "checkmark.circle")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            store.isGitBusy
                                || snapshot.changedFiles.isEmpty
                                || store.commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )

                        Button {
                            store.pushRepository()
                        } label: {
                            Label("Push 到远端", systemImage: "arrow.up.circle")
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.isGitBusy || !snapshot.hasRemote)

                        if store.isGitBusy {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
            }

            Spacer()
        }
        .padding(24)
        .navigationTitle("Git 操作")
    }
}
