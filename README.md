# Skills Hub

纯原生 **SwiftUI macOS 应用**（macOS 14.0+，关闭 App Sandbox），用于通过**单一事实来源（SSOT）+ 一级平铺软链接**机制，统一管理多个 AI 编程智能体（Claude Code、Codex、Pi Agent、Antigravity、OpenCode、Gemini CLI、GitHub Copilot、WorkBuddy、Qoder 及自定义 Agent）的 Skills、项目级挂载与官方内置插件开关。

---

## 核心特性

1. **无状态架构（Stateless）**
   - 不自建开关状态数据库，所有启用/冲突状态均通过文件系统 `lstat` / `readlink` 实时读取。
   - 与终端命令（`ln -s`）100% 互通。
2. **多智能体全局软链接管理**
   - 统一扫描 `~/skills/<group>/<skill_name>/SKILL.md`（支持在「环境与设置」中自定义源目录）。
   - 支持一键切换与按分类批量启用/关闭以下全局目标（可在「环境与设置」中按需勾选显示/隐藏，或添加自定义 Agent 目录）：
     - **Claude Code**：`~/.claude/skills`
     - **Codex**：`~/.codex/skills`（自动忽略系统内置 `.system` 目录）
     - **Pi Agent**：`~/.pi/agent/skills`
     - **Antigravity**：`~/.agents/skills`
     - **OpenCode**：`~/.config/opencode/skills`
     - **Gemini CLI**：`~/.gemini/skills`
     - **GitHub Copilot**：`~/.copilot/skills`
     - **WorkBuddy**：`~/.workbuddy/skills`
     - **Qoder**：`~/.qoder/skills`
   - **安全保护**：取消启用前严格校验目标为软链接，**严禁删除任何实体目录**；存在同名实体目录时标黄提示「实体目录冲突」并提供 Finder 跳转。
3. **项目级挂载与 Git 保护**
   - 支持通过选择器或拖拽添加本地项目，挂载至 `<project>/.agents/skills/<skill_name>`。
   - 若 `<project>/.claude/skills` 不存在，自动创建兼容软链 `../.agents/skills`。
   - 支持一键写入 `<project>/.git/info/exclude`（追加 `.agents/skills` 与 `.claude/skills`）。
4. **技能市场（Skill Registry）与一键入库**
   - 集成 `skills.sh` 榜单（`All Time` / `Trending (24h)` / `Hot`）与关键词搜索。
   - 选中条目可在线预览远端 `SKILL.md` 文档，点击安装通过 `git clone --depth 1` 自动定位并落盘至 `~/skills/<分组>/<skill>`（严格遵守 SSOT），支持安装后立即勾选软链到指定 Agent。
5. **官方内置插件开关与仓库 Git 同步**
   - 安全读写 `~/.codex/config.toml`（保留原有注释与配置）与 `~/.claude/settings.json` 中的官方插件开关。
   - 内置 `~/skills/` Git 状态查看、初始化、全部暂存 Commit 与 Push；支持新机器引导与 `git clone` 恢复。
5. **原生界面与实时同步**
   - 三栏 `NavigationSplitView` 主窗口 + `MenuBarExtra` 菜单栏常驻快捷入口。
   - 基于 `DispatchSource` 的实时目录监听（防抖刷新）。
   - 内置原生 `SKILL.md` 富文本 Markdown 渲染（支持标题、列表、引用、代码块一键复制、GFM 表格及源码切换）。

---

## 首次使用与旧 Skill 归档操作说明

### 1. 仓库目录规范

默认统一源仓库路径为 `~/skills/`，按两级目录组织：

```text
~/skills/
├── claude/
│   └── session-to-obsidian/
│       └── SKILL.md
├── lark/
│   └── lark-doc/
│       └── SKILL.md
└── agents/
    └── find-skills/
        └── SKILL.md
```

### 2. 迁移此前散落在各 Agent 目录的旧 Skill

如果此前在 `~/.claude/skills/`、`~/.codex/skills/`、`~/.pi/agent/skills/` 或 `~/.agents/skills/` 中已经直接存放了实体 Skill 文件夹，有两种归档方式：

#### 方式 A：手工归档

1. 将各 Agent 目录中的实体 Skill 文件夹移动到 `~/skills/<分类>/` 下（例如：`mv ~/.claude/skills/my-skill ~/skills/claude/`）。
2. 注意保留 Codex 系统内置目录 `~/.codex/skills/.system/`，**不要移动它**。
3. 打开 **Skills Hub**，在对应 Skill 的开关中启用目标 Agent，App 会自动在对应目录生成指向 `~/skills/...` 的平铺软链接。
4. 如果某 Agent 目录下仍残留同名实体文件夹，App 会标黄提示**「实体目录冲突」**并锁定开关，点击「在 Finder 中打开」核对并移走实体目录后即可正常切换。

#### 方式 B：使用 AI Agent 一键完成归档（推荐 Prompt）

你可以直接将以下 Prompt 复制给 **Claude Code / Codex / Antigravity**，由智能体自动完成扫描、去重、归档与软链接重建（也可以在 App 的「环境与设置」页面点击「复制 Prompt」）：

```text
请帮我把本机散落在各 AI 智能体目录中的 Skills 归档到统一仓库 `~/skills/`，并原位替换为一级平铺软链接。请严格遵守以下规则：

1. 自动发现并扫描所有存在的智能体 Skills 目录（不限于下列常见目录）：
   - `~/.claude/skills`
   - `~/.codex/skills`（⚠️ 必须跳过 `.system` 系统内置目录，严禁移动或删除）
   - `~/.pi/agent/skills`
   - `~/.agents/skills`
   - `~/.config/opencode/skills`
   - `~/.gemini/skills`
   - `~/.copilot/skills`
   - `~/.workbuddy/skills`
   - `~/.qoder/skills`
   - 同时自动探测本机其他常见或隐藏目录（如 `~/.cursor/skills`、`~/.codeium/windsurf/skills`、`~/.windsurf/skills`、`~/.kiro/skills`、`~/.cline/skills`、`~/.roo/skills`、`~/.config/*/skills`、`~/*/skills` 等实际存在的目录）。

2. 按条目类型分别处理各目录下的一级子条目（跳过 `.DS_Store` 等非 Skill 文件及各智能体受保护的系统目录）：
   - **实体目录**（含 `SKILL.md`）：归档移动到 `~/skills/<group>/<skill_name>/`。
   - **已指向 `~/skills/` 内部的软链接**：说明已受统一仓库管理，直接跳过保留。
   - **指向外部路径的软链接（特殊情况）**：先通过 `readlink` / `realpath` 解析真实源路径；若解析出的目标目录有效且包含 `SKILL.md`，请**完整复制一份真实目录内容**（解引用拷贝实体及附属 `references/`、`scripts/`，切勿破坏或移动外部原始目录）到 `~/skills/<group>/<skill_name>/`，再将原软链接替换为指向 `~/skills/<group>/<skill_name>`。
   - **失效的悬空软链接（broken symlink）**：不要静默删除，请在迁移计划中单独标出并向我确认处理方式。

3. 同名去重与分组归类：
   - 按来源或业务归类到 `~/skills/<group>/<skill_name>/`（例如 `claude/`、`codex/`、`lark/`、`agents/`、`custom/`）。
   - 如果多个目录（含外部软链接解析出的实体）存在同名 Skill：先对比内容差异；内容一致则合并保留一份，内容不同则分别放在各自 `<group>/` 下（绝不互相覆盖）。

4. 重建软链与确认执行：
   - 归档完成后，在原智能体目录创建指向 `~/skills/<group>/<skill_name>` 的一级平铺软链接（`ln -s`），保证所有智能体立即可用。
   - 先列出完整迁移计划（区分：实体移动 / 外部软链实体拷贝 / 已归档跳过 / 悬空软链或冲突）并等我确认；执行完成后输出迁移结果汇总表。
```

### 3. 新机器开箱

- 如果本机已有放在其他路径（如 iCloud 或原有 `~/my-skills/`）的仓库，可在引导页或「环境与设置」中点击**「选择已有目录」**直接切换。
- 如果已托管到远端 Git 仓库，可点击**「从 Git 克隆」**一键拉取恢复。
- 如果是全新环境，点击**「创建默认仓库」**即可生成 `~/skills/agents/hello-skill/SKILL.md` 起步示例。

---

## 环境要求

- **系统**：macOS 14.0+
- **工具链**：Swift 6.0+（仅安装 Xcode Command Line Tools 即可编译运行，无需完整 Xcode）

---

## 快速开始

项目提供了 [Makefile](Makefile) 封装常用指令：

```bash
# 查看所有可用指令
make help

# 打包为 dist/SkillsHub.app 并启动（推荐，不阻塞终端）
make run

# 编译 Debug 版本
make build

# 运行全部核心单元测试 (SkillsHubSelfTest)
make test

# 打包为可双击运行的 dist/SkillsHub.app
make app

# 安装 SkillsHub.app 到 /Applications
make install

# 清理构建缓存与打包产物
make clean
```

---

## 工程结构

```text
skills-hub/
├── DESIGN.md                        # 架构设计与分阶段演进文档
├── Makefile                         # 构建、测试、打包与安装脚本
├── Package.swift                    # SwiftPM 工程定义（零第三方依赖）
├── Resources/
│   └── AppIcon.icns                 # 应用图标
└── Sources/
    ├── SkillsHubCore/               # 核心业务逻辑（无 UI 依赖）
    │   ├── Models/                  # AgentTarget, SkillItem, ProjectItem, PluginItem, SymlinkStatus
    │   └── Services/                # SkillScanner, SymlinkManager, DirectoryWatcher, ProjectStore,
    │                                # PluginConfigManager, GitRepositoryManager, AppSettingsStore
    ├── SkillsHub/                   # macOS SwiftUI 应用层
    │   ├── App/                     # SkillsHubApp (主窗口 + MenuBarExtra)
    │   ├── ViewModels/              # SkillsStore (@Observable)
    │   └── Views/                   # 三栏视图、MarkdownPreviewView、环境与插件/Git 视图
    └── SkillsHubSelfTest/           # 独立单元测试可执行目标（使用临时目录隔离）
```
