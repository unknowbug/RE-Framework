# SELFCHECK-POSIX — 八段自检的 POSIX 对等实现（跨框架同步包）

> 面向读者：**Anchorlaw 维护者**（以及任何持有 `dsh/scripts/selfcheck.ps1` 的同构仓库）。
> 来源：RE-Framework 2026-12-05 的移植实践——主力宿主迁 Linux 后 `pwsh` 不再是前提，本仓补了 `dsh/scripts/selfcheck.sh` + `dsh/scripts/check_installed.py`。
> 用法：把本文件当**移植契约 + 踩坑清单 + 验收用例**；模板段落可直接复制改成自家段号。

---

## 一、为什么同步这件事

两边是同一套宿主适配形态：`dsh/scripts/{install,selfcheck}.ps1` + `dsh/tests/*.{py,mjs}` 门禁 + `~/.dsh` 安装产物。**门禁的价值全在"能跑"**——宿主换到 Linux 而门禁留在 PowerShell，等于整条 self-verification 链路断掉：改动无法自证，只能靠人记。2026-12-05 本次移植的实测结论是：**八段全部可以在 POSIX 上 1:1 复跑，无一段需要 PowerShell 专有能力**。

段号两边不同（RE 把 fixture 组放第 7 段、Anchorlaw 把 scanner self-scan 放第 3 段），所以**要同步的是契约，不是段号**。

---

## 二、必须保持的契约（不变量）

| 契约 | 内容 | 违反后果 |
|---|---|---|
| **门禁脚本同一批** | `sh` 侧只是**调度器**，执法者仍是 `tests/*.mjs` / `tests/*.py` | 两侧各写一份判据 → 立刻分叉，一边绿一边红 |
| **fail-closed** | 门禁 `exit 2`（跑不起来）**按 FAIL 处理**，不是通过 | 重演"静默变绿"（2026-09-23 `Unknown agent preset`、2026-10-10 `{{cwd}}`） |
| **显式缺口开关** | 仅 `DSH_SKIP_PRESET_AUDIT=1` / `DSH_SKIP_PROMPT_VAR_AUDIT=1` 可接受缺口；命名与 ps1 **必须一致** | 两条链路对"能不能跳过"给出不同答案 |
| **退出码** | `0` 全绿 / `1` 有失败 / `2` 参数错误 | CI 与人类脚本的判断依据 |
| **布局感知** | 源码 checkout 用 `node`；`app.asar` 布局用 `ELECTRON_RUN_AS_NODE=1 "<app>"` | Desktop 上普通 Node 的 fs 读不到 asar → 门禁全部 exit 2 |
| **环境变量同名** | `DSH_HOME` / `DSH_CHECKOUT` / `DSH_NODE_EXECUTABLE` / `DSH_INSTALL_DIR` / 两个 `DSH_SKIP_*` | 用户在同一台机器上必须能用同一套 env 跑任一侧 |

RE 侧实现里新增的两个 env（**建议 Anchorlaw 采纳同名**，不采纳也不影响契约）：

| env | 语义 |
|---|---|
| `DSH_REQUIRE_USER_SKILLS=1` | 用户级技能未安装从 `WARN` 升为 `FAIL`（bundle-only 部署合法，默认不该红） |
| `--only 3,5`（CLI 参数） | 单段复跑，改一段查一段，避免每次跑满八段 |

---

## 三、逐段映射（RE 的八段 → 命令 → 依赖）

| 段 | 职责 | 命令 | 需要 harness checkout |
|---|---|---|---|
| [1] | 工具链 + 布局识别 | `python3 --version` / `node --version` | 否 |
| [2] | 技能 manifest | `python3 tests/test_manifest.py` | 否 |
| [3] | 安装产物 | `python3 scripts/check_installed.py` | 否 |
| [4] | 插件工具 schema | `node tests/check_plugin_schema.mjs` | 否 |
| [5] | preset 行解析 | `node tests/audit_preset_rows.mjs` | **是** |
| [6] | preset 模板变量 | `node tests/audit_prompt_variables.mjs` | **是** |
| [7] | fixture 组（target modules / patch 层 / 工作单 / 便携索引 / 契约守卫） | `python3 tests/test_*.py` + `node tests/test_contract_guard.mjs` | 否 |
| [8] | 已知回归 | `node tests/audit_known_regressions.mjs` | 否 |

Anchorlaw 侧对应关系：`[3] scanner self-scan` 在 RE 没有——那是**值得反向借鉴的一段**（用自家 auditor 扫自家 python 源码）；RE 的 `[7] fixture 组` 在 Anchorlaw 侧按自身脚本集合取舍。**段号随意，八类职责不要丢**。

---

## 四、移植时踩到的坑（全部实测，附症状/原因/修法）

### 坑 1：`DSH_NODE_EXECUTABLE` 不等于 asar 布局

- **症状**：源码会话里 `harness layout` 被打成 `asar`。
- **原因**：DSH 在**源码 checkout 会话**里也导出 `DSH_NODE_EXECUTABLE=/usr/local/bin/node`（就是 node 本身）。以"这个变量存在"判 asar 必然误判。
- **修法**：判据改成 **`DSH_INSTALL_DIR` 是否包含 `app.asar`**（这同时与 `.mjs` 门禁内部的判据一致）：
  ```bash
  if [[ -n "${DSH_INSTALL_DIR:-}" && "${DSH_INSTALL_DIR}" == *app.asar* \
        && -n "${DSH_NODE_EXECUTABLE:-}" && -x "${DSH_NODE_EXECUTABLE}" ]]; then
    NODE_CMD=("${DSH_NODE_EXECUTABLE}"); LAYOUT=asar
  fi
  ```
- 顺带：源码会话的 checkout 可由 `DSH_INSTALL_DIR` 反推（`${DSH_INSTALL_DIR%/apps/*}` → 含 `packages/` 的那层）。

### 坑 2：`DSH_CHECKOUT` 写错时，别"硬 FAIL"也别"静默回退"

- **症状 A（静默回退）**：`DSH_CHECKOUT=/nonexistent` 仍旧全绿——自动探测把作者的显式意图覆盖了，等于"指错了却告诉你没事"。
- **症状 B（硬 FAIL）**：改成直接 `fail=1` 之后，`DSH_SKIP_PRESET_AUDIT=1` **也救不回来**——把"显式接受缺口"这条契约废掉了。
- **正确做法**：显式值无效 → **WARN** + 不导出该变量；让门禁自己 `exit 2`，再由第 5/6 段的 skip 开关决定红绿。**fail-closed 的责任在门禁，不在调度器。**

### 坑 3：bash 参数转发把解释器名当成了门禁输入

- **症状**：第 6 段突然报 `2 unknown prompt-variable reference(s)`；第 8 段报 `checked against js` + 17 条 `SKIP 守卫文件缺失`。
- **原因**：`run_gate js "$script"` 里 `shift 3`（只有 2 个位置参数时 shift 失败），`"$@"` 仍是 `("js", "$script")`，被当成**目标文件**传给门禁——门禁于是去扫名为 `js` 的 yml。
- **修法**：第三个参数只有**纯数字**才当 tail 行数，其余全部作为门禁参数转发：
  ```bash
  run_gate() {
    local kind=$1 script=$2 tail_n=0 rc=0
    shift 2
    if [[ $# -gt 0 && "$1" =~ ^[0-9]+$ ]]; then tail_n=$1; shift; fi
    local extra=("$@")
    ...
  }
  ```
- **教训**：`set -u` 救不了这种错，只有**反证跑一遍**能发现。

### 坑 4：`section()` 只 printf 第二个参数 → 标题被腰斩

- **症状**：输出 `[8] known` / `[7] fixture`，后面半句消失。
- **原因**：`printf '[%s] %s\n' "$1" "$2"` 在标题含空格时静默丢词。**看起来只是美观问题，实际会让日志误导读者的段号**。
- **修法**：`section() { local n=$1; shift; printf '\n[%s] %s\n' "$n" "$*"; }`

### 坑 5：JS 门禁里的 `%USERPROFILE%` 兜底在 Linux 变成相对路径

- **症状**：`~/.dsh` 相关判定在 Linux 上指向**当前目录**下的 `.dsh`。
- **原因**：`const HOME = process.env.DSH_HOME ?? join(process.env.USERPROFILE ?? '', '.dsh')` —— `join('', '.dsh')` = 相对路径 `.dsh`。RE 侧这条路只有 `--installed`（历史目录）分支会走到，属于**休眠缺陷**，但移植时一定会有人踩到（RE 已于 2026-12-05 修掉：`import { homedir } from 'node:os'`）。
- **修法**：`import os from 'node:os'` → `join(os.homedir(), '.dsh')`。**建议 Anchorlaw 本次一并改掉。**

### 坑 6：用户级技能目录可能整不存在

- **症状**：`~/.dsh/skills` 不存在（只走 bundle、没跑过 `install` 的机器）→ 三态对账在 Linux 主力机上必然红。
- **原因**：ps1 的语义是"没 manifest = FAIL"，那是 Windows 侧 `install.ps1` 必被执行的语境。
- **修法**：默认 `WARN`（bundle-only 部署合法，技能仍经 preset 的 `customSkillDirs` 可见），`DSH_REQUIRE_USER_SKILLS=1` 才 `FAIL`。**三态检查本身（MISSING / DRIFT / ORPHAN + 命名空间限界 + `.keep-local` 豁免）必须原样保留**。

### 坑 7（不是坑，是资产）：`.gitattributes` 要盯 `*.sh`

Anchorlaw 仓库已经有这条，RE 仓库此前**完全没有** `.gitattributes`，于是 Windows 侧回写把 7 个文件整体转成 CRLF（`git diff` 1662 增 / 1662 删、`--ignore-cr-at-eol` 归零）。对 bash 门禁这不是格式问题而是**致命**问题：

```
bash: ./dsh/scripts/selfcheck.sh: /usr/bin/env: bad interpreter: No such file or directory^M
```

最小防护（本仓已按此补上 `.gitattributes`）：

```gitattributes
*.sh      text eol=lf
*.py      text eol=lf
*.mjs     text eol=lf
*.ps1     text eol=crlf
*.md *.yml *.yaml text
```

---

## 五、可复制模板（骨架，按自家段号改写）

```bash
#!/usr/bin/env bash
# selfcheck.sh — 八段自检的 POSIX 对等实现（与 selfcheck.ps1 同批门禁、同一套 fail-closed 契约）
set -uo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC=$(dirname -- "$SCRIPT_DIR"); REPO=$(dirname -- "$SRC")
fail=0

section() { local n=$1; shift; printf '\n[%s] %s\n' "$n" "$*"; }
ok()   { printf '  OK %s\n' "$*"; }
warn() { printf '  WARN %s\n' "$*"; }
bad()  { printf '  FAIL %s\n' "$*"; fail=1; }

PY=""; for c in python3 python; do command -v "$c" >/dev/null && { PY=$c; break; }; done

# ── 布局识别：判据是 app.asar，不是"有没有 DSH_NODE_EXECUTABLE" ──────────────
NODE_CMD=(node); LAYOUT=unknown
if [[ -n "${DSH_INSTALL_DIR:-}" && "${DSH_INSTALL_DIR}" == *app.asar* \
      && -n "${DSH_NODE_EXECUTABLE:-}" && -x "${DSH_NODE_EXECUTABLE}" ]]; then
  NODE_CMD=("${DSH_NODE_EXECUTABLE}"); LAYOUT=asar
fi
CHECKOUT=""
if [[ -n "${DSH_CHECKOUT:-}" ]]; then
  [[ -d "${DSH_CHECKOUT}/packages" ]] && CHECKOUT="$DSH_CHECKOUT" \
    || warn "DSH_CHECKOUT=${DSH_CHECKOUT} 缺 packages/ —— 门禁将自行 exit 2（可用 DSH_SKIP_*_AUDIT 接受缺口）"
else
  for c in "${DSH_INSTALL_DIR:+${DSH_INSTALL_DIR%/apps/*}}" "$HOME/apps/dsh-src" "$REPO/../deepseek-harness"; do
    [[ -n "$c" && -d "$c/packages" ]] && { CHECKOUT="$c"; break; }
  done
fi
[[ -n "$CHECKOUT" ]] && export DSH_CHECKOUT="$CHECKOUT" && [[ "$LAYOUT" == unknown ]] && LAYOUT=checkout

LOG=$(mktemp); trap 'rm -f "$LOG"' EXIT

# 门禁输出先落盘再展示；第三位纯数字才当 tail 行数，其余转发给门禁
run_gate() {
  local kind=$1 script=$2 tail_n=0 rc=0
  shift 2
  if [[ $# -gt 0 && "$1" =~ ^[0-9]+$ ]]; then tail_n=$1; shift; fi
  local extra=("$@")
  if [[ "$kind" == js ]]; then
    if [[ "$LAYOUT" == asar ]]; then ELECTRON_RUN_AS_NODE=1 "${NODE_CMD[@]}" "$script" "${extra[@]}" >"$LOG" 2>&1 || rc=$?
    else "${NODE_CMD[@]}" "$script" "${extra[@]}" >"$LOG" 2>&1 || rc=$?; fi
  else "$PY" "$script" "${extra[@]}" >"$LOG" 2>&1 || rc=$?; fi
  if [[ $tail_n -gt 0 ]]; then tail -n "$tail_n" "$LOG"; else cat "$LOG"; fi
  return $rc
}

section 1 toolchain
[[ -z "$PY" ]] && bad "python unavailable" || "$PY" --version | sed 's/^/  /'

section 2 skill manifests
run_gate py "$SRC/tests/test_manifest.py" || bad "skill manifest 校验失败"

# … 第 3-8 段同构；第 5/6/8 段按 fail-closed 处理 exit 2：
# rc=$?; [[ $rc -eq 2 ]] && { [[ "${DSH_SKIP_PRESET_AUDIT:-}" == 1 ]] && warn "显式跳过" || bad "无法执行"; }

printf '\n'; [[ $fail -eq 0 ]] && printf '== ALL CHECKS PASSED ==\n' || printf '== CHECKS FAILED ==\n'
exit $fail
```

---

## 六、验收清单（照这个跑，别只看"全绿"）

正向：

```bash
bash dsh/scripts/selfcheck.sh            # 期望：八段全绿，exit 0
bash dsh/scripts/selfcheck.sh --only 3   # 期望：单段复跑，exit 0
```

四条反证（缺一条就等于没验证）：

| # | 命令 | 期望 | 证明什么 |
|---|---|---|---|
| A | `DSH_CHECKOUT=/nonexistent bash dsh/scripts/selfcheck.sh --only 5,6` | `exit 1` + 两条 FAIL | fail-closed 真的会红 |
| B | `DSH_CHECKOUT=/nonexistent DSH_SKIP_PRESET_AUDIT=1 DSH_SKIP_PROMPT_VAR_AUDIT=1 bash ... --only 5,6` | `exit 0` + 两条 WARN | 显式缺口开关仍然有效 |
| C | `DSH_INSTALL_DIR=/tmp/fake/app.asar/x DSH_NODE_EXECUTABLE=$(command -v node) bash ... --only 1,4` | `layout: asar` + `exit 0` | asar 分支不会把门禁跑死 |
| D | `DSH_REQUIRE_USER_SKILLS=1 bash dsh/scripts/selfcheck.sh --only 3` | `exit 1` | 严格模式真的严格 |

回归守护（把"门禁本身"也纳入回归）：在 `audit_known_regressions.mjs` 的 `GUARDS` 里加 `present` 断言——十个门禁脚本名逐一出现在 `selfcheck.sh` 里、`DSH_SKIP_PRESET_AUDIT` 在场、`ELECTRON_RUN_AS_NODE` 在场，外加一条 `absent`：`selfcheck.sh` 里不得出现 `pwsh `（防止哪天被改回成 PowerShell 包装器）。RE 侧这条守卫集叫 `posix-gate-*`（10 条）+ 安装侧 4 条（拒绝安装判据 / `--dry-run` / 安装清单 / 共用 `_layout.sh`）：GUARDS 17 → 32，总数 18 → 33。

---

## 七、install 侧的同构移植（同一套路，六步）

门禁修好只是一半——`install.ps1` 也得有 POSIX 孪生，否则 Linux 上"能验不能装"。RE 侧的 `dsh/scripts/install.sh` 与 ps1 **六步同构**，顺序不能换：

| 步 | 动作 | 为什么必须在这一步 |
|---|---|---|
| 0 | 插件工具 schema 门禁 | 扁平 spec 装上任何位置都会让**所有**会话崩（2026-08-13），必须在写盘之前拦 |
| 1 | 历史错误挂载清理 | 只按 **row** 摘除（`patch_layer.py`），保留注释/BOM/行尾与其他框架的 row；**绝不整文件删除** |
| 2 | bundle 包校验 | `package.json` 的 `name` + `dsh.bundle.patch`，patch 文件必须存在；顺手删旧包名（`@dsh-external/...`）避免 dangling entry |
| 3 | **preset 行门禁 + 模板变量门禁** | 坏行/坏变量"装得进去"，只会在建会话时炸（2026-09-23 / 2026-10-10）。**门禁不过就拒绝安装**，不是装完再自检 |
| 4 | 技能 → 用户级 `~/.dsh/skills` | orphan 清理**限本框架命名空间**（共享树里还有别的框架），`.keep-local` 豁免；复制后立刻算 sha256 |
| 5 | 逐 profile 选中 bundle | `desktop`（Electron-owned）CLI 按名拒绝 → **直接写**同样三件套（bundles 条目 + `link:` 依赖 + `node_modules` 符号链接）；其余走 `dsh plugin --profile <p> add <dir>` |
| 6 | 写安装清单 | `schema_version: 2` + 每件 sha256 + `source_commit`（`git rev-parse`，非 git 源码记 `<unknown>` 而**不静默 fail-open**） |

### install 侧额外的四个坑

1. **CLI 可能根本不存在**：POSIX 机器上常常只有源码 checkout。解析顺序 `DSH_CLI` → `command -v dsh` → `$DSH_INSTALL_DIR/lib/bin.js`（用 `node` 跑）。都没有时**不要假装成功**：仅当 bundle 已在 `dsh.profile.bundles` 且包可解析才按幂等通过，否则报错并给出可复制的命令。
2. **Python 里 `'0'` 是真值**：`dry = sys.argv[10]` 拿到字符串 `'0'` 后 `if dry:` 恒真——安装会"以为在 dry-run"从而**什么都没写**。必须 `dry = flag == '1'`。（本次实测踩到：manifest 明明 17 条却提示 `[dry-run] would write`。）
3. **`--dry-run` 仍要跑只读门禁**：dry-run 的价值是"不写盘也能证明门禁会通过"，把门禁也跳过就退化成打印脚本。
4. **符号链接而不是 junction**：`desktop` profile 的 `node_modules/<scope>/<name>` 在 POSIX 用 `symlink_to(..., target_is_directory=True)`；重复安装要能幂等覆盖（先判 `is_symlink()` 再 unlink）。

### 验收（install 侧）

```bash
bash dsh/scripts/install.sh --dry-run                       # 期望 exit 0，只打印写操作
bash dsh/scripts/install.sh --profile <临时profile>          # 期望真的写入并打印 "wrote install manifest: N artifacts"
bash dsh/scripts/selfcheck.sh --only 3                      # 期望 "content reconciled: N artifacts (0 missing, 0 drift, 0 orphan)"
# 反证：篡改任一已装技能 → 第 [3] 段必须报 DRIFT 且 exit 1（还原后回绿）
echo x >> ~/.dsh/skills/core-plan/SKILL.md && bash dsh/scripts/selfcheck.sh --only 3; echo $?   # 期望 1
```

## 八、双向同步：本次互借的两项

| 方向 | 内容 | 状态 |
|---|---|---|
| Anchorlaw → RE | `.gitattributes` 里 `*.sh text eol=lf`（Anchorlaw 早已有；RE 缺，导致整树 CRLF） | RE 已补 `.gitattributes` |
| Anchorlaw → RE | "用自家 auditor 扫自家源码"那段 self-scan 思路 | RE 暂无（`[3]` 只有安装产物对账） |
| RE → Anchorlaw | 本文件的八段 POSIX 契约 + 7 条踩坑 + 4 条反证用例 | **已落地**：Anchorlaw 0.27.2（`e926061`）新增 `selfcheck.sh` + `install.sh` + `dsh_install_helper.py`，其 SYNC 明记命中四条坑（`DSH_CHECKOUT` 写死 / 安装目录只认 Windows 路径 / `.gitattributes` 只护 `*.sh` / 用户级技能缺失硬判 FAIL）；0.27.3（`9cd253e`）再补 `pick_python()` 解释器自探测 |
| RE → Anchorlaw | **install 侧六步同构 + 4 个额外坑（CLI 缺失 / `'0'` 真值 / dry-run 仍跑门禁 / 符号链接）** | **已落地**（同上，0.27.2 的 `install.sh` 采用六步顺序与 CLI 缺失时的幂等判定） |
| Anchorlaw → RE（反向回流） | 同一纪律用于修掉自身 `[NO SCAN]` 假阴性（`scan_directory` 把「有 findings 的文件数」当「扫过几个文件」）；以及 0.28.0 的 staleness fail-closed / optional-import INFO 级差 | RE 已采纳：`core-judge` 审查项 15 + `swe-guide` 级差说明（v2.22.0） |
| RE → Anchorlaw | `DSH_REQUIRE_USER_SKILLS` / `--only N,N` 两个便利开关 | 建议同名采纳 |

Anchorlaw 侧落地后建议回写四个位置（与 RE 保持一致的习惯）：`dsh/scripts/selfcheck.sh`、`dsh/AGENTS.md` 的八段描述、`CHANGELOG` 一条版本记录、`audit_known_regressions.mjs` 的门禁在场断言。
