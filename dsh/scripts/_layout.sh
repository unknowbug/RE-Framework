#!/usr/bin/env bash
# _layout.sh — 宿主布局识别 + 门禁执行器（install.sh / selfcheck.sh 共用，DON'T DUPLICATE）
#
# 用法（必须先自己定好 SCRIPT_DIR / DSH_SRC / REPO_ROOT）:
#   . "$(dirname -- "$0")/_layout.sh"
#   re_detect_toolchain            # 设 PY / NODE_CMD[] / LAYOUT / CHECKOUT，并 export DSH_CHECKOUT
#   RE_GATE_LOG=$(mktemp)          # 调用方负责清理（re_run_gate 往里写）
#   re_run_gate js tests/x.mjs 0   # 返回门禁退出码；tail=0 全量输出，>0 只显示尾部
#
# 为什么单独成文件：布局判据与"门禁怎么跑"是 install 与 selfcheck 的**同一事实**。
# 各写一份必然漂移——2026-12-05 移植时踩到的坑（见 dsh/SELFCHECK-POSIX.md §四）
# 全部集中在这里，改一次两侧同时生效。

# python 解释器（Kylin 等发行版只有 python3）
re_detect_python() {
  PY=""
  local c
  for c in python3 python; do
    if command -v "$c" >/dev/null 2>&1; then PY="$c"; return 0; fi
  done
  return 1
}

# 宿主布局：
#   asar     DSH_INSTALL_DIR 含 app.asar —— Electron/Desktop 打包安装。普通 Node 的 fs
#            读不到 asar，必须用 ELECTRON_RUN_AS_NODE=1 "<app>" 跑 .mjs 门禁。
#   checkout 存在 <root>/packages —— 源码 checkout。注意：**源码会话里
#            DSH_NODE_EXECUTABLE 就是 /usr/local/bin/node**，它存在不能作为 asar 证据
#            （这是 2026-12-05 实测踩到的第 1 个坑）。
re_detect_layout() {
  NODE_CMD=(node)
  LAYOUT=unknown
  CHECKOUT=""

  if [[ -n "${DSH_INSTALL_DIR:-}" && "${DSH_INSTALL_DIR}" == *app.asar* \
        && -n "${DSH_NODE_EXECUTABLE:-}" && -x "${DSH_NODE_EXECUTABLE}" ]]; then
    NODE_CMD=("${DSH_NODE_EXECUTABLE}")
    LAYOUT=asar
  fi

  if [[ -n "${DSH_CHECKOUT:-}" ]]; then
    # 显式值必须有效。无效时**不静默回退**（那会让"指错了却全绿"），也不硬 FAIL
    # （那会把 DSH_SKIP_*_AUDIT 的显式缺口契约废掉，第 2 个坑）——由调用方报 WARN，
    # 让门禁自己 exit 2，再由既定契约判红绿。
    if [[ -d "${DSH_CHECKOUT}/packages" ]]; then
      CHECKOUT="$DSH_CHECKOUT"
    fi
  else
    local c
    for c in "${DSH_INSTALL_DIR:+${DSH_INSTALL_DIR%/apps/*}}" \
             "$HOME/apps/dsh-src" \
             "$HOME/work/git/deepseek-harness" \
             "$HOME/work/dev/deepseek-harness" \
             "$HOME/git/deepseek-harness" \
             "$REPO_ROOT/../deepseek-harness"; do
      if [[ -n "$c" && -d "$c/packages" ]]; then CHECKOUT="$c"; break; fi
    done
  fi
  if [[ -n "$CHECKOUT" ]]; then
    export DSH_CHECKOUT="$CHECKOUT"
    [[ "$LAYOUT" == unknown ]] && LAYOUT=checkout
  fi
}

re_detect_toolchain() {
  re_detect_python || PY=""
  re_detect_layout
}

re_layout_line() {
  if [[ "$LAYOUT" == asar ]]; then
    printf 'harness layout: asar (%s)\n' "${NODE_CMD[0]}"
  elif [[ "$LAYOUT" == checkout ]]; then
    printf 'harness layout: checkout (%s)\n' "$CHECKOUT"
  else
    printf 'harness layout: unknown\n'
  fi
}

# re_run_gate <py|js> <script> <tail_lines|0> [门禁自身参数...]
# 输出先落 $RE_GATE_LOG 再按需展示；第三位只有纯数字才当 tail 行数，其余一律转发
# （第 3 个坑：无条件 shift 3 会把 "js" 当成门禁的目标文件传进去）。
re_run_gate() {
  local kind=$1 script=$2 tail_n=0 rc=0
  shift 2
  if [[ $# -gt 0 && "$1" =~ ^[0-9]+$ ]]; then tail_n=$1; shift; fi
  local extra=("$@")
  : >"$RE_GATE_LOG"
  if [[ "$kind" == js ]]; then
    if [[ "$LAYOUT" == asar ]]; then
      ELECTRON_RUN_AS_NODE=1 "${NODE_CMD[@]}" "$script" "${extra[@]}" >"$RE_GATE_LOG" 2>&1 || rc=$?
    else
      "${NODE_CMD[@]}" "$script" "${extra[@]}" >"$RE_GATE_LOG" 2>&1 || rc=$?
    fi
  else
    "$PY" "$script" "${extra[@]}" >"$RE_GATE_LOG" 2>&1 || rc=$?
  fi
  if [[ $tail_n -gt 0 ]]; then tail -n "$tail_n" "$RE_GATE_LOG"; else cat "$RE_GATE_LOG"; fi
  return $rc
}
