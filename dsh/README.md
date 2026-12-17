# RE-Framework — DSH Host Adaptation (`dsh/`)

**RE-Framework v3（逆向 + 编程通用工程方法论框架）的 DSH（DeepSeek Harness）宿主适配层。**

本子树位于 RE-Framework 仓库内，与 Reasonix 侧（`skills/`、`spec/`、`templates/`、`knowledge-builtin/`、`scripts/`）共存——**同一框架，单一仓库，双宿主适配不分裂**。由 DSH agent（RE-Framework maintainer）维护。

## 这是什么

把 RE-Framework 的四大能力搬进 DSH 并持续维护：

| 能力 | DSH 形态 |
|------|----------|
| 17 个方法论技能（core/re-binary/re-code/swe 四模块 + ref-maintain） | `skills/` → **用户级全局 `~/.dsh/skills/`**（任何 preset/工作目录的会话按需加载）+ preset 内嵌（re-framework 完整工作台） |
| 3 个工具（status/merge-index/init）+ 契约守卫 | 仅 re-framework preset（`ref_*` 工具是框架 python 脚本/模块管理器的包装；其他会话用 pwsh 直接跑脚本） |
| Phase 0-3 工作流 + 执行强制链（scout/fan-out/judge/knowledge） | agent preset `re-framework`（人格 + subagent 隔离） |
| manifest 守护 | `tests/test_manifest.py`（命名/frontmatter/技能集/交叉引用）+ `SYNC.md`（溯源） |

## 可见性设计（v2.1 修订，2026-08-15 用户拍板：无 global 工具组）

- **技能用户级全局**：17 个 ref-* 装到 `~/.dsh/skills/`，任何会话（任何 preset、任何工作目录）按需加载——方法论在任何项目（如 CoreSwap）用标准工具集即可执行；与 Anchorlaw 的 anchor-*（同样用户级全局）命名空间独立（ref-*/anchor-*），互不冲突。技能是纯指令，加载不触碰工作区外文件，无沙箱问题。
- **工具仅 preset**：3 个 `ref_*` 工具（status / merge_index / init）只在 re-framework preset 会话出现——它们是框架脚本与目标模块管理器的便利包装，其他会话直接用 pwsh 跑脚本即可，无需全局工具组。
- **权限边界**（实测）：跨工作区**读**放行、**写**仅限会话工作区——项目侧操作（读框架源 + 写目标项目工作区内）pwsh 直接可跑。

## 快速开始

```bash
# 1. 安装/同步到 DSH 运行时（preset + 用户级技能）
bash dsh/scripts/install.sh        # POSIX：Linux/macOS 主力宿主（--dry-run 只打印写操作）
pwsh dsh/scripts/install.ps1       # Windows

# 2. 八段自检（工具链 / 技能 manifest / 安装产物 / 插件 schema / preset 行 / 模板变量 / fixture / 已知回归）
bash dsh/scripts/selfcheck.sh      # POSIX：Linux/macOS 主力宿主（--only 3,5 可单段复跑）
pwsh dsh/scripts/selfcheck.ps1     # Windows
```

装完后，**任何 preset 会话**（standard 等）都能在技能目录看到 17 个 ref-* 技能按需加载；选 **re-framework** preset 另有完整工作台（人格 + 3 个 `ref_*` 工具）。工作目录指向项目本身（如 `E:\PYTHON\CoreSwap`）即可，无需指向本仓库。

## DSH Desktop 端（2026-11-13）

DSH Desktop（Electron）把运行时打进 `resources/app.asar`，profile 是 `~/.dsh/profiles/desktop`（**Electron-owned**）。`install.ps1` 一轮同时维护所有 profile（desktop / tavern / web）：

- **desktop**：脚本直接写 `dsh.profile.bundles` + `link:` 依赖 + `node_modules/@unknowerror/...` junction——CLI 按设计拒绝 `desktop` 这个 profile 名（`apps/cli/src/args.ts` rejectElectronProfile），直接写出的内容与 `dsh plugin add` 同形。
- **tavern / web / 源码 checkout**：仍走 `dsh plugin --profile web add <dsh 目录>`。

门禁布局感知：源码 checkout 用 `node`；Desktop 用 `ELECTRON_RUN_AS_NODE=1 "<app>.exe"`（普通 Node 的 fs 读不到 asar），行门禁从 `node_modules/@deepseek-ai/*` 取包、变量门禁扫编译后的 `lib/`；布局由 `DSH_NODE_EXECUTABLE` / `DSH_INSTALL_DIR`（指向 asar 内，按 `app.asar` 切分）自动判定。安装后需**重启 Desktop** 并新开会话选择 RE-Framework；17 个 ref-* 技能在任何 Desktop 会话都可见（用户级全局）。

## 目录结构

```
dsh/
├── skills/                # 17 个技能事实源（直接维护；Reasonix 时代的生成器已归档）
├── plugins/               # 工具插件事实源（re-framework-tools.js，config.tools 控制注册子集）
├── cordis.patch.yml       # agent preset 声明（ACTIVE carrier，DSH >= 0.1.7）
├── package.json           # bundle 身份（dsh.bundle.patch + exports["./plugin"]）
├── scripts/               # install.{sh,ps1}（部署）/ selfcheck.{sh,ps1}（自检）/ _layout.sh（共用布局+门禁执行器）
├── tests/                 # test_manifest.py + check_plugin_schema.mjs + audit_preset_rows.mjs + audit_prompt_variables.mjs
├── SYNC.md                # 与 Reasonix 侧的同步溯源戳
├── PORT-ASSESSMENT.md     # 移植评估（历史存档）
└── AGENTS.md              # DSH 维护入口（agent 每会话加载）
```

## 维护约定

- **单一事实源**：`skills/`（技能正文，直接维护）、`plugins/re-framework-tools.js`（工具插件）、**`cordis.patch.yml`（agent preset 声明，ACTIVE carrier）**、`package.json`（bundle 身份）——只改这四处，然后跑 `scripts/install.ps1`
- **安装产物**：`<profile>/package.json` 的 `dsh.profile.bundles`（**preset 的存在性由它决定**，DSH >= 0.1.7）、`~/.dsh/skills/ref-*`（用户级全局技能，含 `.re-framework-manifest.yaml`）——**禁止手改**
- **已删除路径**：`dsh/preset/`（2026-09-23 删）与 `~/.dsh/.agent-presets/re-framework/`（死目录，可删）均为 DSH 0.1.7 载体迁移前的遗留物，**没有任何代码读它们**
- 改动后必须八段全绿——**Linux/macOS `bash scripts/selfcheck.sh`，Windows `pwsh scripts/selfcheck.ps1`**（同一批门禁脚本）。八段：工具链 / 技能 manifest / bundle 选中 + 产物对账 / 插件 schema / preset 行解析门禁 / preset 模板变量门禁 / 目标模块 + 守卫 + patch 层 fixture 门禁 / 已知回归门禁）
- **目标模块化（spec §5.7）**：`scripts/target_modules.py`（derive / verify G1-G10 / plan-apply-rollback / repair）+ 插件契约守卫（R1/R3/R5，`REF_GUARD=off` 自救并审计）；自检第 7 段跑 fixture 测试
- **patch 层（install/selfcheck 共用）**：`scripts/patch_layer.py` 按 **row** 判定与摘除（`--has-row` / `--remove-row`），保留注释/BOM/行尾/同 `insert` 的兄弟条目；home 级 `~/.dsh/cordis.patch.yml` 是**合法层**，存在 ≠ 违规，**绝不整文件删除**
- **preset 模板变量**：persona prefix/suffix 等模板在**渲染期严格解析** `{{name}}`，只认 harness 当前注册的变量（DSH 0.2.x 起仅 `provider` / `model`；**工作目录不再有 `cwd` 变量**，见 `working-directory:current` 运行时上下文）。改模板后跑 `tests/audit_prompt_variables.mjs`（自检第 6 段）
- 多框架共存：技能/工具命名空间按框架前缀隔离（ref-*/ref_* 与 anchor-*/anchorlaw_*）；`<profile>/cordis.patch.yml` 是用户级工具登记点（insert 形态），可查可控；**工具 parameters 必须编译后 JSON Schema（挂载前跑 tests/check_plugin_schema.mjs）**

## 依赖

- Python 3.x（脚本仅 stdlib；`merge_index.py` 需 PyYAML）
- Node.js **≥ 24.22.3**（或 26.13.1；DSH 0.2.3-alpha.1 起的硬要求；`tests/*.mjs` 门禁与插件加载都跑在 Node 上）
- 验证协议引用 [Anchorlaw v0.28.6](https://github.com/unknowbug/anchorlaw)（协议引用，不复制实现；swe 模块可选装 anchorlaw CLI）
