# Skills Hub 原生应用实现与架构演进总结

> 本文档总结了 **Skills Hub** macOS 原生应用从零搭建到完成三阶段核心功能、工程化打包及易用性调整的完整脉络，作为后续迭代与维护的参考基线。

---

## 一、 环境基线与工程选型

- **目标平台与工具链**：`macOS 14.0+`（本机验证环境为 macOS 15.6 / Apple Swift 6.2），**关闭 App Sandbox**，零第三方库依赖。
- **工程组织方式（SwiftPM）**：
  - 当前环境仅安装 Command Line Tools（无完整 Xcode / `xcodebuild`，SDK 不含 `XCTest`），因此采用 **SwiftPM（[Package.swift](Package.swift)）** 组织为三部分：
    1. `SkillsHubCore`（纯业务逻辑库，无 UI 依赖）
    2. `SkillsHub`（SwiftUI macOS 桌面应用 + 菜单栏常驻入口）
    3. `SkillsHubSelfTest`（独立命令行单元测试目标，使用临时目录隔离，不触碰本机真实配置）

---

## 二、 分阶段核心能力落地

### 1. Stage 1（MVP）：全局软链接管理与三栏主界面
- **数据模型**：
  - [AgentTarget.swift](Sources/SkillsHubCore/Models/AgentTarget.swift)：预置 4 个全局智能体目标目录（`Claude Code`、`Codex`、`Pi Agent`、`Antigravity`），并在 `Codex` 中配置忽略 `.system`。
  - [SymlinkStatus.swift](Sources/SkillsHubCore/Models/SymlinkStatus.swift)：精确区分 `linked`、`linkedElsewhere`、`conflictEntity`、`notLinked` 四种状态。
  - [SkillItem.swift](Sources/SkillsHubCore/Models/SkillItem.swift)：记录分组、目录名、Frontmatter 元数据、正文与同级附属文件/目录。
- **核心服务**：
  - [SkillScanner.swift](Sources/SkillsHubCore/Services/SkillScanner.swift)：扫描两级 `<group>/<skill_name>/SKILL.md` 结构并解析顶部 YAML Frontmatter。
  - [SymlinkManager.swift](Sources/SkillsHubCore/Services/SymlinkManager.swift)：基于 `lstat` / `destinationOfSymbolicLink` 无状态读取软链接状态；移除软链接前强制校验 `S_IFLNK`，**严禁删除任何实体目录**；屏蔽 `.system` 等受保护名称。

### 2. Stage 2：项目级挂载、实时监听与菜单栏
- **项目级挂载**：
  - [ProjectItem.swift](Sources/SkillsHubCore/Models/ProjectItem.swift) & [ProjectStore.swift](Sources/SkillsHubCore/Services/ProjectStore.swift)：将用户常用项目路径持久化至 `~/Library/Application Support/SkillsHub/projects.json`。
  - 支持**两种挂载视角**：
    1. **以项目为中心**（左栏「我的项目」）：选中项目后可单个切换、整组/批量挂载或卸载，并一键写入 `<project>/.git/info/exclude`。
    2. **以 Skill 为中心**（右栏 [SkillDetailView.swift](Sources/SkillsHub/Views/SkillDetailView.swift)）：在全局视图下直接勾选目标项目或「选择项目目录挂载…」，挂载至 `<project>/.agents/skills/<skill>`，并在 `.claude/skills` 不存在时自动补齐 `../.agents/skills` 兼容软链。
- **实时目录监听**：
  - [DirectoryWatcher.swift](Sources/SkillsHubCore/Services/DirectoryWatcher.swift)：基于 `DispatchSource.makeFileSystemObjectSource` 监听源仓库、4 个 Agent 目录及已注册项目目录变更并防抖刷新。
- **菜单栏常驻**：
  - [SkillsHubApp.swift](Sources/SkillsHub/App/SkillsHubApp.swift)：提供 `MenuBarExtra` 快捷切换面板与自定义 `18×18` 模板菜单栏图标（适配浅色/深色系统栏）。

### 3. Stage 3：官方插件开关与仓库 Git 同步
- **插件配置管理**：
  - [PluginItem.swift](Sources/SkillsHubCore/Models/PluginItem.swift) & [PluginConfigManager.swift](Sources/SkillsHubCore/Services/PluginConfigManager.swift)：逐行更新 `~/.codex/config.toml`（保留原有注释与配置）以及原子更新 `~/.claude/settings.json` 中的 `enabledPlugins`。
- **仓库 Git 管理**：
  - [GitRepositoryManager.swift](Sources/SkillsHubCore/Services/GitRepositoryManager.swift)：后台线程执行 `git` 检查状态、初始化（`git init`）、全部暂存提交（`git add -A && git commit`）、推送（`git push`）及跨机恢复时的 `git clone`。

---

## 三、 关键架构决策与体验打磨

1. **统一默认源仓库路径定为 `~/skills/`**：
   - 从最初设计中的 `~/my-skills/`、中间尝试的 `~/.my-skills/`，最终统一收敛为直观且无隐藏前缀的 **`~/skills/`**（[AppSettingsStore.swift](Sources/SkillsHubCore/Services/AppSettingsStore.swift) 支持自定义覆盖与一键恢复默认）。
2. **旧 Skill 归档策略收敛（人工/Agent 辅助说明替代 App 内自动迁移）**：
   - 为保持 App 职责纯粹与文件系统安全，**撤回**了 App 内自动扫描/移动散落实体目录的逻辑；改为在 [EnvironmentView.swift](Sources/SkillsHub/Views/EnvironmentView.swift) 与 [README.md](README.md) 中提供**手工归档规范**及可一键复制的 **AI Agent 归档 Prompt**，引导用户借助智能体安全完成迁移与软链重建。
3. **新机器开箱可用性（Onboarding & 环境自检）**：
   - 当 `~/skills/` 不存在时，中栏展示引导页，支持「创建默认仓库（含示例 `hello-skill`）」、「选择已有目录」与「从 Git 克隆」。
   - 「环境与设置」页面集中展示源仓库、4 个 Agent 目录（支持一键初始化缺失目录）与插件配置文件状态。
4. **原生 `SKILL.md` 富文本 Markdown 渲染**：
   - [MarkdownPreviewView.swift](Sources/SkillsHub/Views/MarkdownPreviewView.swift) 零依赖实现标题、代码块（带语言标签与复制按钮）、有序/无序列表、引用块、分割线、行内样式以及 **GFM 表格**渲染，并支持「渲染预览 / 源码」切换。
5. **工程化交付与启动体验修复**：
   - 新增 [Makefile](Makefile)（`help` / `build` / `release` / `run` / `run-fg` / `test` / `app` / `install` / `clean`）与 [.gitignore](.gitignore)。
   - 生成多分辨率应用图标 [AppIcon.icns](Resources/AppIcon.icns) 并打入 `dist/SkillsHub.app`。
   - 修复 `make run` 阻塞终端与裸二进制窗口未前置问题：使用 `AppDelegate.applicationDidFinishLaunching` 激活窗口，`make run` 改为打包并以 `open dist/SkillsHub.app` 异步拉起。

---

## 四、 当前目录清单与验证基线

- **核心文档与脚本**：[DESIGN.md](DESIGN.md)、[README.md](README.md)、[Makefile](Makefile)、[Package.swift](Package.swift)、[.gitignore](.gitignore)、[AppIcon.icns](Resources/AppIcon.icns)。
- **源码结构**：
  - `Sources/SkillsHubCore/`：`Models/`（5 个模型）、`Services/`（7 个核心服务）。
  - `Sources/SkillsHub/`：`App/`（`SkillsHubApp.swift`）、`ViewModels/`（`SkillsStore.swift`）、`Views/`（8 个视图文件）。
  - `Sources/SkillsHubSelfTest/main.swift`：7 组自动化测试（`runScannerTests`、`runSymlinkTests`、`runProjectTests`、`runDirectoryWatcherTests`、`runPluginConfigTests`、`runGitRepositoryTests`、`runOnboardingAndSettingsTests`）。
- **验证状态**：`make test` 全部 7 组测试通过（`ALL TESTS PASSED`），`make app` Release 编译打包成功。
