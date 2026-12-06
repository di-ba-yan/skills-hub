import SkillsHubCore
import SwiftUI

struct PluginsListView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        List(selection: $store.selectedPluginID) {
            ForEach(PluginProvider.allCases) { provider in
                let items = store.plugins.filter { $0.provider == provider }
                if !items.isEmpty {
                    Section(provider.displayName) {
                        ForEach(items) { plugin in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(plugin.displayName)
                                        .font(.headline)
                                    if let marketplace = plugin.marketplace {
                                        Text(marketplace)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                Toggle("", isOn: Binding(
                                    get: { plugin.isEnabled },
                                    set: { newValue in
                                        MainActor.assumeIsolated {
                                            store.setPluginEnabled(newValue, plugin: plugin)
                                        }
                                    }
                                ))
                                .toggleStyle(.switch)
                                .labelsHidden()
                            }
                            .padding(.vertical, 3)
                            .tag(plugin.id)
                        }
                    }
                }
            }
        }
        .navigationTitle("插件开关")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.reload()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
            }
        }
        .overlay {
            if store.plugins.isEmpty {
                ContentUnavailableView(
                    "未检测到官方插件配置",
                    systemImage: "puzzlepiece.extension",
                    description: Text("请确认 ~/.codex/config.toml 或 ~/.claude/settings.json 中存在插件配置")
                )
            }
        }
    }
}

struct PluginDetailView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        if let plugin = store.selectedPlugin {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plugin.displayName)
                            .font(.title2.bold())
                        Text("\(plugin.provider.displayName) · \(plugin.pluginKey)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(isOn: Binding(
                        get: { plugin.isEnabled },
                        set: { newValue in
                            MainActor.assumeIsolated {
                                store.setPluginEnabled(newValue, plugin: plugin)
                            }
                        }
                    )) {
                        Text(plugin.isEnabled ? "已启用" : "已禁用")
                    }
                    .toggleStyle(.switch)
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("配置文件路径")
                        .font(.headline)
                    HStack {
                        Text(plugin.configURL.path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Spacer()
                        Button {
                            store.revealInFinder(plugin.configURL)
                        } label: {
                            Label("在 Finder 中显示", systemImage: "folder")
                        }
                    }
                }

                if let marketplace = plugin.marketplace {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("来源市场")
                            .font(.headline)
                        Text(marketplace)
                            .font(.body.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
            }
            .padding(24)
            .navigationTitle(plugin.displayName)
        } else {
            ContentUnavailableView(
                "请选择一个插件",
                systemImage: "puzzlepiece.extension",
                description: Text("从左侧列表选择插件以查看配置文件与开关状态")
            )
        }
    }
}
