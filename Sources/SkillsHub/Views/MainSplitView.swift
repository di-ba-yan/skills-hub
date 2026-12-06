import SwiftUI

struct MainSplitView: View {
    @Bindable var store: SkillsStore

    var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
                .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } content: {
            switch store.selectedSidebarItem {
            case .plugins:
                PluginsListView(store: store)
                    .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 460)
            case .gitStatus:
                GitChangesListView(store: store)
                    .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 460)
            case .all, .group, .project, .none:
                SkillListView(store: store)
                    .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 460)
            }
        } detail: {
            switch store.selectedSidebarItem {
            case .plugins:
                PluginDetailView(store: store)
            case .gitStatus:
                GitActionsDetailView(store: store)
            case .all, .group, .project, .none:
                SkillDetailView(store: store)
            }
        }
        .alert(
            "操作提示",
            isPresented: Binding(
                get: { store.lastErrorMessage != nil },
                set: { if !$0 { store.lastErrorMessage = nil } }
            )
        ) {
            Button("确定", role: .cancel) {
                store.lastErrorMessage = nil
            }
        } message: {
            Text(store.lastErrorMessage ?? "")
        }
    }
}
