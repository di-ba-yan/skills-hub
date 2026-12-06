import AppKit
import SkillsHubCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

@main
struct SkillsHubApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = SkillsStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Skills Hub", id: "main") {
            MainSplitView(store: store)
                .frame(minWidth: 960, minHeight: 620)
        }
        .defaultSize(width: 1120, height: 720)

        MenuBarExtra {
            MenuBarContentView(store: store) {
                openWindow(id: "main")
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        } label: {
            Image(nsImage: Self.makeMenuBarIcon())
                .accessibilityLabel("Skills Hub")
        }
    }

    private static func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let roundedRect = rect.insetBy(dx: 1.5, dy: 1.5)
            let border = NSBezierPath(roundedRect: roundedRect, xRadius: 4.5, yRadius: 4.5)
            border.lineWidth = 1.4
            NSColor.labelColor.setStroke()
            border.stroke()

            let config = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .bold)
            if let symbol = NSImage(systemSymbolName: "link", accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let symSize = symbol.size
                let drawRect = NSRect(
                    x: (rect.width - symSize.width) / 2,
                    y: (rect.height - symSize.height) / 2,
                    width: symSize.width,
                    height: symSize.height
                )
                symbol.draw(in: drawRect)
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

private struct MenuBarContentView: View {
    @Bindable var store: SkillsStore
    let openMainWindow: () -> Void

    var body: some View {
        Text("Skills Hub · \(store.skills.count) 个 Skill")
            .font(.headline)

        Divider()

        ForEach(store.agentTargets) { target in
            Menu("\(target.displayName)（已启用 \(store.linkedCount(for: target))）") {
                ForEach(store.skills) { skill in
                    let isLinked = store.status(for: skill, target: target).isLinkedToSource
                    Button {
                        store.toggle(skill: skill, target: target)
                    } label: {
                        if isLinked {
                            Label("\(skill.name) (\(skill.group))", systemImage: "checkmark")
                        } else {
                            Text("\(skill.name) (\(skill.group))")
                        }
                    }
                }
            }
        }

        if !store.plugins.isEmpty {
            Divider()
            Menu("官方插件（\(store.plugins.filter(\.isEnabled).count)/\(store.plugins.count)）") {
                ForEach(store.plugins) { plugin in
                    Button {
                        store.togglePlugin(plugin)
                    } label: {
                        if plugin.isEnabled {
                            Label("\(plugin.provider.displayName): \(plugin.displayName)", systemImage: "checkmark")
                        } else {
                            Text("\(plugin.provider.displayName): \(plugin.displayName)")
                        }
                    }
                }
            }
        }

        if !store.projects.isEmpty {
            Divider()
            Menu("我的项目（\(store.projects.count)）") {
                ForEach(store.projects) { project in
                    Button("\(project.name)（\(store.mountedCount(for: project)) 个已挂载）") {
                        store.selectedSidebarItem = .project(project.id)
                        openMainWindow()
                    }
                }
            }
        }

        Divider()

        Button("打开主窗口") {
            openMainWindow()
        }
        Button("刷新状态") {
            store.reload()
        }
        Divider()
        Button("退出 Skills Hub") {
            NSApplication.shared.terminate(nil)
        }
    }
}
