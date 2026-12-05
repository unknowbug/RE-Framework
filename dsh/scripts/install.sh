#!/usr/bin/env bash
# install.sh — 把 RE-Framework DSH bundle 装/同步进 DSH 运行时（POSIX / Linux 主力实现）
#
# 与 dsh/scripts/install.ps1 **同一步骤、同一套门禁、同一套失败即中止**：
#   0. 插件工具 schema 门禁（2026-08-13 事故：扁平 spec → 全部会话崩）—— 装之前先拦
#   1. 清理历史错误挂载（home/profile patch 里的 re-framework-tools-global row 按 row 摘除、
#      删 ~/.dsh/plugins/re-framework/ 与 profile 局部插件副本）——**绝不整文件删除**
#   2. 校验 bundle 包（package.json 的 name + dsh.bundle.patch，patch 文件必须存在）
#   3. preset 行门禁 + 模板变量门禁（装之前拦：坏行/坏变量装得进去，只会在建会话时炸）
#   4. 技能 → 用户级全局 (~/.dsh/skills)，命名空间内的 orphan 清理（`.keep-local` 豁免）
#   5. 逐 profile 选中 bundle：desktop 直接写（CLI 按名拒绝该 profile），其余走
#      `dsh plugin --profile <p> add <bundle 目录>`；CLI 不可用且已选中时按幂等通过
#   6. 写安装清单（schema_version 2 + 每件 sha256）——selfcheck 第 [3] 段据此对账
#
# 用法:
#   bash dsh/scripts/install.sh [--profile NAME] [--dry-run] [--help]
#
# 环境变量:
#   DSH_HOME             默认 ~/.dsh
#   DSH_CHECKOUT         harness 源码 checkout（不给则自动探测）
#   DSH_NODE_EXECUTABLE   Electron 可执行文件（asar 布局下用它跑 .mjs 门禁）
#   DSH_CLI              自定义 dsh CLI 命令（如 "node /path/to/apps/cli/lib/bin.js"）
#
# 退出码: 0 成功 / 1 失败（任一门禁不过、任一写入出错）/ 2 参数错误
set -uo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DSH_SRC=$(dirname -- "$SCRIPT_DIR")
REPO_ROOT=$(dirname -- "$DSH_SRC")
SKILL_NAMESPACE='^(core|re|recode|swe|ref)-'
ROW_ID='re-framework-tools-global'
LEGACY_BUNDLES=('@dsh-external/dsh-re-framework')

PROFILE_NAME=""
DRY_RUN=0
usage() { sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) PROFILE_NAME="${2:-}"; shift 2 ;;
    --profile=*) PROFILE_NAME="${1#*=}"; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1（--help 看用法）" >&2; exit 2 ;;
  esac
done

die() { printf '  FAIL %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
note(){ printf '  - %s\n' "$*"; }
ok()  { printf '  OK %s\n' "$*"; }
# 写操作统一入口：dry-run 只打印
mutate() {
  if [[ $DRY_RUN -eq 1 ]]; then printf '  [dry-run] %s\n' "$*"; return 0; fi
  "$@"
}

. "$SCRIPT_DIR/_layout.sh"
re_detect_toolchain
[[ -n "$PY" ]] || die "python interpreter not found (tried python3, python)"

DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
USER_SKILLS="$DSH_HOME_DIR/skills"
PROFILES_DIR="$DSH_HOME_DIR/profiles"
BUNDLE_DIR="$DSH_SRC"

say "== RE-Framework DSH bundle install (POSIX) =="
re_layout_line
say "bundle      : $BUNDLE_DIR"
say "dshHome     : $DSH_HOME_DIR"
say "user skills : $USER_SKILLS (user-global, any session)"
[[ $DRY_RUN -eq 1 ]] && say "mode        : dry-run（只读门禁照跑，写操作只打印）"

RE_GATE_LOG=$(mktemp "${TMPDIR:-/tmp}/re-install.XXXXXX") || exit 1
trap 'rm -f "$RE_GATE_LOG"' EXIT

# CLI 解析（desktop profile 不走 CLI）
CLI=()
if [[ -n "${DSH_CLI:-}" ]]; then
  read -r -a CLI <<<"$DSH_CLI"
elif command -v dsh >/dev/null 2>&1; then
  CLI=(dsh)
elif [[ -n "${DSH_INSTALL_DIR:-}" && -f "${DSH_INSTALL_DIR}/lib/bin.js" ]]; then
  CLI=("${NODE_CMD[0]}" "${DSH_INSTALL_DIR}/lib/bin.js")
fi

# ── 0. 插件工具 schema 门禁（装之前拦）──────────────────────────────────────
say ""
say "[0] plugin tool schemas"
re_run_gate js "$DSH_SRC/tests/check_plugin_schema.mjs" 0 || die "plugin tool-schema check failed - refusing to install"

# ── 1. 清理历史错误挂载 ────────────────────────────────────────────────────
say ""
say "[1] legacy mount cleanup"
PATCH_LAYER="$DSH_SRC/scripts/patch_layer.py"
HOME_PATCH="$DSH_HOME_DIR/cordis.patch.yml"

withdraw_row() {   # $1 = patch 文件
  local patch=$1
  if [[ $DRY_RUN -eq 1 ]]; then
    if "$PY" "$PATCH_LAYER" --has-row "$patch" --row-id "$ROW_ID" >/dev/null 2>&1; then
      printf '  [dry-run] would withdraw row %s from %s\n' "$ROW_ID" "$patch"
    fi
    return 0
  fi
  local out rc=0
  out=$("$PY" "$PATCH_LAYER" --remove-row "$patch" --row-id "$ROW_ID" --backup 2>&1) || rc=$?
  [[ $rc -eq 0 ]] || die "failed to withdraw $ROW_ID from $patch (nothing was written): $out"
  case "$out" in *removed*) note "withdrew $ROW_ID from $patch (row only; comments/BOM/other rows kept)" ;; esac
}

[[ -f "$HOME_PATCH" ]] && withdraw_row "$HOME_PATCH"

LEGACY_PLUGINS="$DSH_HOME_DIR/plugins/re-framework"
if [[ -d "$LEGACY_PLUGINS" ]]; then
  mutate rm -rf "$LEGACY_PLUGINS" && [[ $DRY_RUN -eq 0 ]] && note "removed legacy $LEGACY_PLUGINS (wrong location)"
fi

mapfile -t PROFILES < <("$PY" - "$PROFILES_DIR" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
if root.is_dir():
    for p in sorted(root.iterdir()):
        if p.is_dir() and p.name != 'node_modules' and (p / 'package.json').is_file():
            print(p.name)
PY
)
for prof in "${PROFILES[@]:-}"; do
  [[ -z "$prof" ]] && continue
  pdir="$PROFILES_DIR/$prof"
  [[ -f "$pdir/cordis.patch.yml" ]] && withdraw_row "$pdir/cordis.patch.yml"
  if [[ -d "$pdir/plugins/re-framework" ]]; then
    mutate rm -rf "$pdir/plugins/re-framework" \
      && [[ $DRY_RUN -eq 0 ]] && note "removed $pdir/plugins/re-framework (profile-local plugin copy)"
  fi
done
[[ ${#PROFILES[@]} -eq 0 ]] && note "no profile found under $PROFILES_DIR (skills still installed user-globally)"

# ── 2. bundle 包校验 ───────────────────────────────────────────────────────
say ""
say "[2] bundle package"
eval "$("$PY" - "$BUNDLE_DIR/package.json" <<'PY'
import json, shlex, sys
from pathlib import Path
m = json.loads(Path(sys.argv[1]).read_text('utf-8'))
name = m.get('name') or ''
patch = ((m.get('dsh') or {}).get('bundle') or {}).get('patch') or ''
print(f"BUNDLE_NAME={shlex.quote(name)}")
print(f"PATCH_REL={shlex.quote(patch)}")
PY
)"
[[ -f "$BUNDLE_DIR/package.json" ]] || die "bundle manifest missing: $BUNDLE_DIR/package.json"
[[ -n "$BUNDLE_NAME" ]] || die "$BUNDLE_DIR/package.json declares no name"
[[ -n "$PATCH_REL" ]] || die "$BUNDLE_DIR/package.json declares no dsh.bundle.patch"
BUNDLE_PATCH="$BUNDLE_DIR/$PATCH_REL"
[[ -f "$BUNDLE_PATCH" ]] || die "bundle patch missing: $BUNDLE_PATCH"
ok "bundle: $BUNDLE_NAME  patch: $PATCH_REL"

# ── 3. preset 行 + 模板变量门禁（装之前拦）─────────────────────────────────
say ""
say "[3] preset gates (rows + template variables)"
re_run_gate js "$DSH_SRC/tests/audit_preset_rows.mjs" 0 || die "preset row gate failed - refusing to install"
re_run_gate js "$DSH_SRC/tests/audit_prompt_variables.mjs" 0 || die "preset template-variable gate failed - refusing to install"

# ── 4. 技能 → 用户级全局 ───────────────────────────────────────────────────
say ""
say "[4] user-global skills"
"$PY" - "$DSH_SRC/skills" "$USER_SKILLS" "$SKILL_NAMESPACE" "$DRY_RUN" <<'PY' || die "skill sync failed"
import re, shutil, sys
from pathlib import Path
src, dst, ns, dry = Path(sys.argv[1]), Path(sys.argv[2]), re.compile(sys.argv[3]), sys.argv[4] == '1'
if not src.is_dir():
    print('  - source skills/ missing; skip'); raise SystemExit(0)
if dst.is_dir():
    for d in sorted(p for p in dst.iterdir() if p.is_dir()):
        if not ns.match(d.name):
            continue                      # 其他框架（如 anchor-*）绝对不碰
        if (d / '.keep-local').exists():
            print(f'  - kept local override (marker .keep-local): {d.name}'); continue
        if not (src / d.name).exists():
            if dry: print(f'  [dry-run] would remove orphan user-global skill: {d.name}')
            else:
                shutil.rmtree(d); print(f'  - removed orphan user-global skill: {d.name} (dropped upstream)')
if dry:
    print(f'  [dry-run] would copy {len(list(src.iterdir()))} skill dir(s) -> {dst}')
else:
    dst.mkdir(parents=True, exist_ok=True)
    for item in sorted(src.iterdir()):
        target = dst / item.name
        if item.is_dir():
            if target.exists(): shutil.rmtree(target)
            shutil.copytree(item, target)
        else:
            shutil.copy2(item, target)
    n = len([p for p in dst.iterdir() if p.is_dir() and ns.match(p.name)])
    print(f'  OK user-global skills: {n} ref-family directories (expected 17)')
PY

# ── 5. 逐 profile 选中 bundle ──────────────────────────────────────────────
say ""
say "[5] profile bundle selection"
if [[ -n "$PROFILE_NAME" ]]; then
  TARGETS=("$PROFILE_NAME")
elif [[ ${#PROFILES[@]} -gt 0 ]]; then
  TARGETS=("${PROFILES[@]}")
else
  TARGETS=()
fi
SELECTED=()

bundle_spec="link:$BUNDLE_DIR"
for prof in "${TARGETS[@]:-}"; do
  [[ -z "$prof" ]] && continue
  pdir="$PROFILES_DIR/$prof"
  [[ -f "$pdir/package.json" ]] || die "profile '$prof' has no package.json at $pdir"

  if [[ "$prof" == "desktop" ]]; then
    # Electron-owned profile：CLI 按设计拒绝这个 profile 名，直接写与 CLI 同形的三件套。
    "$PY" - "$pdir" "$BUNDLE_NAME" "$bundle_spec" "$BUNDLE_DIR" "${LEGACY_BUNDLES[@]}" "$DRY_RUN" <<'PY' || die "failed to wire the desktop profile"
import json, os, sys
from pathlib import Path
pdir, name, spec, bundle_dir = Path(sys.argv[1]), sys.argv[2], sys.argv[3], Path(sys.argv[4])
legacy, dry = sys.argv[5:-1], sys.argv[-1] == '1'
manifest = pdir / 'package.json'
m = json.loads(manifest.read_text('utf-8'))
profile = m.setdefault('dsh', {}).setdefault('profile', {})
bundles = profile.setdefault('bundles', [])
deps = m.setdefault('dependencies', {})
for old in legacy:
    if old == name: continue
    if old in bundles:
        bundles.remove(old); print(f'  - dropped legacy bundle {old} from {pdir.name}')
    if old in deps:
        del deps[old]
    link = pdir / 'node_modules' / old
    if link.exists() and not dry:
        import shutil; shutil.rmtree(link, ignore_errors=True); print(f'  - removed legacy link {old}')
if name not in bundles: bundles.append(name)
deps[name] = spec
if dry:
    print(f'  [dry-run] would write {manifest} (bundles += {name}, dependencies[{name}] = {spec})')
else:
    manifest.write_text(json.dumps(m, indent=2, ensure_ascii=False) + '\n', 'utf-8')
    link = pdir / 'node_modules' / name
    link.parent.mkdir(parents=True, exist_ok=True)
    if link.is_symlink() or link.exists():
        if link.is_symlink() or link.is_file():
            link.unlink()
    if not link.exists():
        link.symlink_to(bundle_dir, target_is_directory=True)
    print(f'  OK bundle installed + selected directly (Electron-owned profile: the CLI refuses "{pdir.name}")')
PY
    SELECTED+=("$prof")
    continue
  fi

  # 常规 profile：CLI 的 reconcile() 会把条目追加进有序的 dsh.profile.bundles
  if [[ ${#CLI[@]} -eq 0 ]]; then
    # 没有 CLI 时不要假装成功：只有"已选中且包可解析"才按幂等通过。
    if "$PY" - "$pdir" "$BUNDLE_NAME" "$BUNDLE_DIR" <<'PY'
import json, sys
from pathlib import Path
pdir, name, bundle = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
m = json.loads((pdir / 'package.json').read_text('utf-8'))
bundles = ((m.get('dsh') or {}).get('profile') or {}).get('bundles') or []
link = pdir / 'node_modules' / name
raise SystemExit(0 if (name in bundles and (link.exists() or link.is_symlink()) and bundle.is_dir()) else 1)
PY
    then
      ok "profile '$prof' already selects $BUNDLE_NAME (CLI unavailable — verified state)"
      SELECTED+=("$prof")
      continue
    fi
    die "profile '$prof' does not select $BUNDLE_NAME and no dsh CLI is available (set DSH_CLI, or run: dsh plugin --profile $prof add $BUNDLE_DIR)"
  fi
  for old in "${LEGACY_BUNDLES[@]}"; do
    [[ "$old" == "$BUNDLE_NAME" ]] && continue
    if [[ $DRY_RUN -eq 1 ]]; then
      printf '  [dry-run] would run: %s plugin --profile %s remove %s\n' "${CLI[*]}" "$prof" "$old"
    else
      out=$("${CLI[@]}" plugin --profile "$prof" remove "$old" 2>&1) && note "removed legacy bundle $old"
    fi
  done
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '  [dry-run] would run: %s plugin --profile %s add %s\n' "${CLI[*]}" "$prof" "$BUNDLE_DIR"
    SELECTED+=("$prof")
    continue
  fi
  out=$("${CLI[@]}" plugin --profile "$prof" add "$BUNDLE_DIR" 2>&1) || { printf '%s\n' "$out"; die "failed to install the bundle into profile '$prof'"; }
  printf '%s\n' "$out"
  ok "bundle installed + selected in dsh.profile.bundles (profile: $prof)"
  SELECTED+=("$prof")
done

# ── 6. 安装清单（身份 + sha256，selfcheck 第 [3] 段据此对账）────────────────
say ""
say "[6] install manifest"
SRC_COMMIT=$("git" -C "$DSH_SRC" rev-parse HEAD 2>/dev/null) || SRC_COMMIT="<unknown>"
[[ -n "$SRC_COMMIT" ]] || SRC_COMMIT="<unknown>"
INSTALLED_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
SELECTED_CSV=$(IFS=', '; echo "${SELECTED[*]:-}")

"$PY" - "$USER_SKILLS/.re-framework-manifest.yaml" "$BUNDLE_DIR" "$USER_SKILLS" \
        "$SRC_COMMIT" "$INSTALLED_AT" "$BUNDLE_NAME" "$PATCH_REL" "$SELECTED_CSV" \
        "$SKILL_NAMESPACE" "$DRY_RUN" <<'PY' || die "failed to write the install manifest"
import hashlib, re, sys
from pathlib import Path
(manifest, bundle_dir, user_skills, commit, installed_at,
 name, patch_rel, selected_csv, ns, dry_flag) = sys.argv[1:11]
dry = dry_flag == '1'      # 注意：'0' 在 Python 里是真值，必须显式比较
ns_re = re.compile(ns)
user_skills = Path(user_skills)
rows = []
if user_skills.is_dir():
    for f in sorted(user_skills.rglob('*')):
        if not f.is_file() or f.name == '.re-framework-manifest.yaml':
            continue
        if not ns_re.match(f.parent.name):
            continue                        # 只登记本框架命名空间内的技能
        rel = f.relative_to(user_skills).as_posix()
        rows.append((f"skills/{rel}", f, hashlib.sha256(f.read_bytes()).hexdigest()))
selected = [s.strip() for s in selected_csv.split(',') if s.strip()]
lines = [
    'schema_version: 2',
    '# Auto-generated by install.sh - do not hand-edit (regenerated on install).',
    f'source_root: {Path(bundle_dir).as_posix()}',
    f'source_commit: {commit}',
    f'installed_at: {installed_at}',
    f'bundle_name: {name}',
    f'bundle_patch: {patch_rel}',
    'selected_in_profiles: [' + ', '.join(f"'{s}'" for s in selected) + ']',
    'artifacts:',
]
for rid, path, digest in sorted(rows):
    lines += [f'  - id: {rid}', f'    target: {path.as_posix()}', f'    sha256: {digest}']
text = '\n'.join(lines) + '\n'
if dry:
    print(f'  [dry-run] would write {manifest} ({len(rows)} artifacts @ {commit})')
else:
    Path(manifest).write_text(text, 'utf-8')
    print(f'  wrote install manifest: {len(rows)} artifacts @ {commit}')
PY

say ""
say "Installed:"
say "  bundle : $BUNDLE_NAME ($BUNDLE_DIR)"
if [[ ${#SELECTED[@]} -gt 0 ]]; then
  say "  selected in profile(s): $(IFS=', '; echo "${SELECTED[*]}")"
else
  say "  selected in profile(s): (none - no DSH profile found)"
fi
say ""
say "Next: run scripts/selfcheck.sh to verify; open a NEW session (or wait for the"
say "      profile hot-reload) and pick the 'RE-Framework' agent preset."
