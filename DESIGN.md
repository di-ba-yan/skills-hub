# Skills Hub (macOS 原生版) — 上下文与落地方案

> 本文档用于在独立新会话中快速恢复上下文并指导 **Skills Hub** macOS 应用的设计与开发。

---

## 一、 项目背景与核心设计原则

### 1. 解决的痛点
本机同时使用多个 AI 编程智能体（Claude Code、Codex、Pi Agent、Antigravity），此前存在同一 Skill 在多处重复拷贝、版本不一致、开关不直观、项目级挂载繁琐以及官方内置插件（如 Figma）难以集中管理的问题。

### 2. 必须遵守的架构原则
1. **单一事实来源（SSOT）+ 软链接一级平铺**：
   - 所有 Skill 实体目录统一存储在 `/Users/lhqs/my-skills/<group>/<skill_name>/`。
   - 各智能体仅扫描 `skills/` 下的一级子目录（`<skills_dir>/<skill_name>/SKILL.md`），因此软链接必须平铺挂在各 Agent 的一级目录下。
2. **App 无状态（Stateless）**：
   - App **不自建数据库**记录开关状态，所有状态实时从文件系统（`lstat` / `readlink`）读取。
   - 保证与终端命令（`ln -s`、`~/my-skills/sync-skills.sh`）100% 互通，即使卸载 App，所有 Skill 与软链接依然完整可用。
3. **安全保护**：
   - 取消启用（删除软链接）前必须校验目标是否为软链接（`URLResourceKey.isSymbolicLinkKey`），**严禁删除任何实体目录**。
   - 若目标位置存在同名实体目录，UI 标黄提示“实体目录冲突”，并提供“在 Finder 中打开”操作。

---

## 二、 本机环境上下文（已整理就绪）

### 1. 统一 Skill 源目录：`/Users/lhqs/my-skills/`
当前已按如下两级结构归档完成：
- `lark/`（22 个 `lark-*` 飞书系列 Skill）
- `claude/`（`session-to-obsidian`、`skill-creator`）
- `codex/`（`session-to-obsidian`，保留差异版本）
- `agents/`（`find-skills`）
- 现有参考脚本与文档：
  - `/Users/lhqs/my-skills/sync-skills.sh`（CLI 软链接同步脚本，支持单个、`<group>/<skill>`、`--group`、`--project`、`--unlink`）
  - `/Users/lhqs/my-skills/README.md`（管理规范与命令手册）

### 2. 全局智能体目标目录对照

| 标识 | 智能体 | 目标 `skills` 目录 | 注意事项 |
| :--- | :--- | :--- | :--- |
| `claude` | Claude Code | `/Users/lhqs/.claude/skills` | — |
| `codex` | Codex | `/Users/lhqs/.codex/skills` | 目录内含系统内置 `.system/`（6 个），扫描和清理时必须忽略 `.system` |
| `pi` | Pi Agent | `/Users/lhqs/.pi/agent/skills` | — |
| `agents` | Antigravity / 通用 | `/Users/lhqs/.agents/skills` | — |

### 3. 项目级挂载约定
将 Skill 关联到指定项目 `<project_dir>` 时：
1. 在 `<project_dir>/.agents/skills/<skill_name>` 创建指向源 Skill 的软链接。
2. 若 `<project_dir>/.claude/skills` 不存在，自动创建兼容目录软链：`<project_dir>/.claude/skills -> ../.agents/skills`。
3. 可选写入 `<project_dir>/.git/info/exclude`（追加 `.agents/skills` 与 `.claude/skills`），防止本机绝对路径软链接被误提交到团队 Git 仓库。

### 4. 官方内置插件配置文件（已核实路径）
- **Codex**：`/Users/lhqs/.codex/config.toml`
  - 示例插件配置：`[plugins."figma@openai-api-curated"]` 下的 `enabled = true/false`
- **Claude Code**：`/Users/lhqs/.claude/settings.json`
  - 示例插件配置：`"figma@claude-plugins-official": true/false`（位于 `enabledPlugins` 或顶层插件配置中，修改前需保留原 JSON 结构与格式化）

---

## 三、 技术选型与工程约束

- **技术栈**：纯原生 **SwiftUI**（目标系统 **macOS 14.0+**）。
- **沙盒策略**：**关闭 App Sandbox**（非 App Store 分发，本地自用编译），以便无障碍读写 `~/.claude`、`~/.codex`、`~/.pi`、`~/.agents` 及任意项目路径。
- **依赖原则**：尽量零外部第三方重依赖，使用系统原生 `FileManager`、`DispatchSource` / `FSEvents`、`Process`（用于 Git 状态）。
- **应用形态**：**主窗口（三栏 `NavigationSplitView`）+ 菜单栏（`MenuBarExtra`）**，关闭主窗口后可常驻顶部菜单栏快速切换。

---

## 四、 界面与核心模块设计

### 1. 主窗口三栏布局（`NavigationSplitView`）
1. **左栏（Sidebar）**：
   - **全局仓库**：全部 Skills、以及动态读取 `~/my-skills/` 下的分类目录（`lark`、`claude`、`codex`、`agents` 等）。
   - **我的项目**：支持通过文件夹选择器或拖拽添加常用项目；选中项目后，中栏与右栏切换为该项目的挂载管理视图。
   - **插件开关**：Codex / Claude Code 内置插件状态管理。
2. **中栏（Content List）**：
   - 搜索框（按名称、分类、描述过滤）+ 按当前分类批量启用/关闭按钮。
   - 列表项显示 Skill 名称、描述摘要，以及 4 个 Agent 的紧凑状态指示/快捷点选。
3. **右栏（Detail Inspector）**：
   - **控制区**：4 个 Agent（全局模式）或当前项目（项目模式）的独立 Toggle；冲突检测警告与“在 Finder 中显示”、“在编辑器/终端打开”快捷操作。
   - **预览区**：解析并渲染 `SKILL.md` 内容，列出同级 `references/`、`scripts/` 辅助文件。

### 2. 核心 Swift 模块划分
- `SkillScanner`：扫描 `~/my-skills/` 两级目录，识别 `SKILL.md` 并轻量解析顶部 YAML Frontmatter（`name`、`description`）。
- `SymlinkManager`：
  - 状态检测：`linked`（指向当前源）、`linkedElsewhere`（指向别处）、`conflictEntity`（存在实体目录）、`notLinked`。
  - 原子操作：创建软链接、安全移除软链接、项目挂载与 `.claude/skills` 兼容链接补齐、`.git/info/exclude` 追加。
- `DirectoryWatcher`：监听 `~/my-skills/` 与 4 个 Agent 目标目录变更，保证终端操作与 UI 状态实时同步。
- `ProjectStore`：持久化用户添加的项目路径列表（`UserDefaults` 或 `Application Support` JSON）。
- `PluginConfigManager`：安全读写 `~/.codex/config.toml` 与 `~/.claude/settings.json` 中的插件启用状态。

---

## 五、 分阶段开发计划（先 MVP，再迭代）

- **Stage 1（MVP v0.1）**：
  - 搭建 SwiftUI 工程（关闭 Sandbox，配置 macOS 14+）。
  - 实现 `SkillScanner` + `SymlinkManager` + 三栏主窗口。
  - 跑通全局 4 个 Agent 的搜索、分类筛选、软链接独立开关、`SKILL.md` 预览与冲突提示。
- **Stage 2（v0.2）**：
  - 增加项目级挂载管理（添加/移除项目、单 Skill/整组挂载、`.git/info/exclude` 一键写入）。
  - 增加 `DirectoryWatcher` 实时目录监听与 `MenuBarExtra` 菜单栏快捷入口。
- **Stage 3（v0.3）**：
  - 接入 `PluginConfigManager`（Codex / Claude Code 内置插件开关）。
  - 增加 `~/my-skills/` Git 状态查看与一键 Commit/Push（如需要）。
