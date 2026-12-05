#!/usr/bin/env bash
# selfcheck.sh — RE-Framework DSH 八段自检（POSIX / Linux 一等公民实现）
#
# 与 dsh/scripts/selfcheck.ps1 **逐段对等**：同样的八段、同样的环境变量、
# 同样的 fail-closed 契约（门禁跑不起来 = 失败，不是通过）。主力宿主已是 Linux，
# 因此这条链路不再依赖 PowerShell。
#
# 八段（与 selfcheck.ps1 一一对应）:
#   [1] toolchain            python / node 可用性 + harness 布局识别
#   [2] skill manifests      dsh/tests/test_manifest.py（kebab 命名 / frontmatter / 技能集 / 交叉引用）
#   [3] installed artifacts  dsh/scripts/check_installed.py
#                            （3a bundle 被某 profile 选中 / 3b 用户级内容 sha256 对账 /
#                              3c global 工具组已撤销 + home patch 无我们的 row）
#   [4] plugin tool schemas  dsh/tests/check_plugin_schema.mjs（2026-08-13 事故：扁平 spec → 全会话崩）
#   [5] preset row audit     dsh/tests/audit_preset_rows.mjs（2026-09-09 改名 / 2026-09-23 载体迁移）
#   [6] prompt variables     dsh/tests/audit_prompt_variables.mjs（2026-10-10 事故：{{cwd}} 被上游删除）
#   [7] fixture gates        target_modules / home_patch / work_order / portable_index / contract_guard
#   [8] known regressions    dsh/tests/audit_known_regressions.mjs（已修缺陷逐条复断言）
#
# 环境变量:
#   DSH_HOME                    默认 ~/.dsh
#   DSH_CHECKOUT                harness 源码 checkout（不给则按常见路径自动探测）
#   DSH_NODE_EXECUTABLE         Electron 可执行文件（asar 布局；用 ELECTRON_RUN_AS_NODE=1 跑 .mjs）
#   DSH_SKIP_PRESET_AUDIT=1     显式接受第 [5] 段缺口（默认 fail-closed）
#   DSH_SKIP_PROMPT_VAR_AUDIT=1 显式接受第 [6] 段缺口（默认 fail-closed）
#   DSH_REQUIRE_USER_SKILLS=1   要求用户级技能已安装（默认 WARN：bundle-only 部署合法）
#
# 用法: bash dsh/scripts/selfcheck.sh [--only 3,5] [--help]
# 退出码: 0 = 八段全绿; 1 = 有失败; 2 = 参数错误

set -uo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DSH_SRC=$(dirname -- "$SCRIPT_DIR")          # 仓库内 dsh/
REPO_ROOT=$(dirname -- "$DSH_SRC")           # 仓库根
SKILL_NAMESPACE='^(core|re|recode|swe|ref)-'

fail=0
ONLY=""
usage() { sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --only) ONLY="${2:-}"; shift 2 ;;
    --only=*) ONLY="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1（--help 看用法）" >&2; exit 2 ;;
  esac
done
want() { [[ -z "$ONLY" ]] && return 0; [[ ",$ONLY," == *",$1,"* ]]; }

section() { local n=$1; shift; printf '\n[%s] %s\n' "$n" "$*"; }
ok()      { printf '  OK %s\n' "$*"; }
warn()    { printf '  WARN %s\n' "$*"; }
bad()     { printf '  FAIL %s\n' "$*"; fail=1; }

# ── 工具链与宿主布局（判据与 install.sh 共用 _layout.sh，单一事实源）────────
. "$SCRIPT_DIR/_layout.sh"
re_detect_toolchain
if [[ -n "${DSH_CHECKOUT:-}" && -z "$CHECKOUT" ]]; then
  warn "DSH_CHECKOUT=${DSH_CHECKOUT} 不是 harness checkout（缺 packages/）—— 门禁将自行 exit 2（可用 DSH_SKIP_*_AUDIT 显式接受缺口）"
fi

printf '== RE-Framework DSH self-check (POSIX) ==\n'
re_layout_line

RE_GATE_LOG=$(mktemp "${TMPDIR:-/tmp}/re-selfcheck.XXXXXX") || exit 2
trap 'rm -f "$RE_GATE_LOG"' EXIT
# 薄封装：门禁执行本体在 _layout.sh，这里只保留本脚本的调用习惯。
run_gate() { re_run_gate "$@"; }

# ── [1] 工具链 ───────────────────────────────────────────────────────────────
if want 1; then
  section 1 toolchain
  if [[ -z "$PY" ]]; then
    bad "python not available (tried python3, python)"
  else
    "$PY" --version 2>&1 | sed 's/^/  /'
  fi
  if [[ "$LAYOUT" == asar ]]; then
    "${NODE_CMD[0]}" --version 2>/dev/null | sed 's/^/  electron-as-node /'
  elif command -v node >/dev/null 2>&1; then
    node --version 2>/dev/null | sed 's/^/  node /'
  else
    bad "node not available — 第 [4]-[8] 段的 JS 门禁无法执行"
  fi
  [[ "$LAYOUT" == unknown ]] \
    && warn "harness 布局未识别（第 [5]/[6] 段 fail-closed；设 DSH_CHECKOUT 指向源码 checkout）"
fi

# ── [2] 技能 manifest ────────────────────────────────────────────────────────
if want 2; then
  section 2 skill manifests
  if [[ -z "$PY" ]]; then bad "python unavailable"; else
    run_gate py "$DSH_SRC/tests/test_manifest.py" || bad "skill manifest 校验失败"
  fi
fi

# ── [3] 安装产物 ─────────────────────────────────────────────────────────────
if want 3; then
  section 3 installed artifacts
  if [[ -z "$PY" ]]; then bad "python unavailable"; else
    extra=()
    [[ "${DSH_REQUIRE_USER_SKILLS:-}" == 1 ]] && extra+=(--require-user-skills)
    run_gate py "$DSH_SRC/scripts/check_installed.py" 0 \
      --repo-root "$REPO_ROOT" \
      --dsh-home "${DSH_HOME:-$HOME/.dsh}" \
      --namespace "$SKILL_NAMESPACE" "${extra[@]}" || bad "安装产物对账失败（见上）"
  fi
fi

# ── [4] 插件工具 schema ──────────────────────────────────────────────────────
if want 4; then
  section 4 plugin tool schemas
  run_gate js "$DSH_SRC/tests/check_plugin_schema.mjs" || bad "插件工具 schema 不是编译后的 JSON Schema"
fi

# ── [5] preset 行解析（fail-closed）──────────────────────────────────────────
if want 5; then
  section 5 preset row resolvability
  run_gate js "$DSH_SRC/tests/audit_preset_rows.mjs"; rc=$?
  if [[ $rc -eq 2 ]]; then
    if [[ "${DSH_SKIP_PRESET_AUDIT:-}" == 1 ]]; then
      warn "preset 行门禁被显式跳过（DSH_SKIP_PRESET_AUDIT=1）"
    else
      bad "行门禁无法执行（harness 不可读）—— 设 DSH_CHECKOUT，或用 DSH_SKIP_PRESET_AUDIT=1 显式接受缺口"
    fi
  elif [[ $rc -ne 0 ]]; then
    bad "存在不可解析的 preset 行 —— 上游改名/删包"
  fi
fi

# ── [6] preset 模板变量（fail-closed）────────────────────────────────────────
if want 6; then
  section 6 preset template variables
  run_gate js "$DSH_SRC/tests/audit_prompt_variables.mjs"; rc=$?
  if [[ $rc -eq 2 ]]; then
    if [[ "${DSH_SKIP_PROMPT_VAR_AUDIT:-}" == 1 ]]; then
      warn "模板变量门禁被显式跳过（DSH_SKIP_PROMPT_VAR_AUDIT=1）"
    else
      bad "变量门禁无法执行（harness 不可读）—— 设 DSH_CHECKOUT，或用 DSH_SKIP_PROMPT_VAR_AUDIT=1 显式接受缺口"
    fi
  elif [[ $rc -ne 0 ]]; then
    bad "preset 模板引用了未注册的提示词变量 —— 上游删除/改名"
  fi
fi

# ── [7] fixture 门禁 ────────────────────────────────────────────────────────
if want 7; then
  section 7 fixture gates "(target modules / patch layer / work order / portable index / contract guard)"
  if [[ -z "$PY" ]]; then bad "python unavailable"; else
    run_gate py "$DSH_SRC/tests/test_target_modules.py" 6 || bad "target_modules fixture 测试失败"
    run_gate py "$DSH_SRC/tests/test_home_patch.py" 2     || bad "patch 层原语测试失败"
    run_gate py "$DSH_SRC/tests/test_work_order.py" 2     || bad "工作单契约测试失败"
    run_gate py "$DSH_SRC/tests/test_portable_index.py" 2 || bad "便携索引数据测试失败"
  fi
  run_gate js "$DSH_SRC/tests/test_contract_guard.mjs" || bad "契约守卫测试失败"
fi

# ── [8] 已知回归 ────────────────────────────────────────────────────────────
if want 8; then
  section 8 known regressions
  run_gate js "$DSH_SRC/tests/audit_known_regressions.mjs"; rc=$?
  if [[ $rc -eq 2 ]]; then
    bad "回归门禁无法判定（守卫文件缺失）—— fail-closed"
  elif [[ $rc -ne 0 ]]; then
    bad "已有回归复现 —— 见上面的 REGRESS 行"
  fi
fi

printf '\n'
if [[ $fail -eq 0 ]]; then
  printf '== ALL CHECKS PASSED ==\n'
else
  printf '== CHECKS FAILED ==\n'
fi
exit $fail
