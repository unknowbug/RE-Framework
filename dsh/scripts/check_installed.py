#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""check_installed.py — selfcheck 第 [3] 段「安装产物」的 POSIX 实现。

selfcheck.ps1 第 3 段的语义（2026-09-23 事故后定型）在这里逐条对等复刻：

  3a. **bundle 被某 profile 的 `dsh.profile.bundles` 选中**——DSH >= 0.1.7 下
      preset 的存在性只由这一条决定；旧目录 `~/.dsh/.agent-presets/<id>/` 没有任何
      代码读取，检查它 = 静默变绿（"自检全绿、resume 报 Unknown agent preset"）。
  3b. **用户级技能内容对账**（manifest 的 sha256 三态 MISSING / DRIFT / ORPHAN）。
      计数只能证明"17 个目录存在"，证明不了内容一致。
      Linux 侧差异：很多部署只走 bundle（技能在 preset 内可见），没有 `~/.dsh/skills`。
      此时默认 WARN，`--require-user-skills` 或 `DSH_REQUIRE_USER_SKILLS=1` 升为 FAIL。
  3c. **global 工具组必须已撤销**：任何 profile patch 不得残留
      `re-framework-tools-global` row、不得有 profile 局部 `plugins/re-framework`；
      home 级 patch（`~/.dsh/cordis.patch.yml`）是**合法层**——只要不带我们那条 row
      就通过（row 级判定走 `patch_layer.py`，与本脚本共享同一原语）。

用法:
    python3 check_installed.py --repo-root <repo> [--dsh-home <dir>]
                              [--namespace '^(core|re|recode|swe|ref)-']
                              [--require-user-skills]

退出码: 0 = 全通过（WARN 不算失败，除非 --require-user-skills）; 1 = 有 FAIL; 2 = 参数/IO 错误
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

DEFAULT_NAMESPACE = r"^(core|re|recode|swe|ref)-"
WITHDRAWN_ROW = "re-framework-tools-global"


def say(msg: str = "") -> None:
    print(msg, flush=True)


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_manifest(path: Path) -> list[dict]:
    """行的扁平 YAML（install.ps1 写出的 manifest v2）：只认 id / target / sha256。"""
    entries: list[dict] = []
    cur: dict | None = None
    for line in path.read_text("utf-8", "replace").splitlines():
        m = re.match(r"^\s*-\s+id:\s*(.+)$", line)
        if m:
            if cur:
                entries.append(cur)
            cur = {"id": m.group(1).strip()}
            continue
        if cur is None:
            continue
        m = re.match(r"^\s+target:\s*(.+)$", line)
        if m:
            cur["target"] = m.group(1).strip().strip("'\"")
            continue
        m = re.match(r"^\s+sha256:\s*(.+)$", line)
        if m:
            cur["sha256"] = m.group(1).strip().strip("'\"")
    if cur:
        entries.append(cur)
    return entries


def read_json(path: Path):
    try:
        return json.loads(path.read_text("utf-8"))
    except (OSError, json.JSONDecodeError):
        return None


def profile_dirs(dsh_home: Path) -> list[Path]:
    root = dsh_home / "profiles"
    if not root.is_dir():
        return []
    return sorted(p for p in root.iterdir()
                  if p.is_dir() and p.name != "node_modules" and (p / "package.json").is_file())


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo-root", required=True)
    ap.add_argument("--dsh-home", default=os.environ.get("DSH_HOME") or str(Path.home() / ".dsh"))
    ap.add_argument("--namespace", default=DEFAULT_NAMESPACE)
    ap.add_argument("--require-user-skills", action="store_true",
                    default=os.environ.get("DSH_REQUIRE_USER_SKILLS") == "1")
    a = ap.parse_args()

    repo = Path(a.repo_root).resolve()
    dsh_home = Path(a.dsh_home).expanduser()
    namespace = re.compile(a.namespace)
    fail = 0

    # ── 3a. bundle 选中 ────────────────────────────────────────────────────
    bundle_name = None
    pkg = read_json(repo / "dsh" / "package.json") or read_json(repo / "package.json")
    if pkg:
        bundle_name = pkg.get("name")
    if not bundle_name:
        say("  FAIL: 读不到 bundle 名（dsh/package.json 的 name）")
        fail = 1
    else:
        profiles = profile_dirs(dsh_home)
        selected_in: list[str] = []
        for pd in profiles:
            pj = read_json(pd / "package.json")
            if not isinstance(pj, dict):
                continue
            bundles = ((pj.get("dsh") or {}).get("profile") or {}).get("bundles") or []
            if isinstance(bundles, list) and bundle_name in bundles:
                selected_in.append(pd.name)
        if not profiles:
            say(f"  FAIL: {dsh_home / 'profiles'} 下没有任何 DSH profile —— bundle 无从被选中")
            fail = 1
        elif not selected_in:
            say(f"  FAIL: bundle '{bundle_name}' 未被任何 profile 的 dsh.profile.bundles 选中 —— 跑 install")
            fail = 1
        else:
            say(f"  OK bundle selected: {bundle_name} (profile(s): {', '.join(selected_in)})")

    # ── 3b. 用户级技能内容对账 ─────────────────────────────────────────────
    user_skills = dsh_home / "skills"
    manifest = user_skills / ".re-framework-manifest.yaml"
    if not manifest.is_file():
        msg = (f"用户级技能未安装（{user_skills} 无 manifest）—— 仅在 preset 内可见，"
               f"全局会话看不到 ref-family 技能")
        if a.require_user_skills:
            say(f"  FAIL: {msg}（DSH_REQUIRE_USER_SKILLS=1）")
            fail = 1
        else:
            say(f"  WARN: {msg}；需要全局可见时跑 install（或用 DSH_REQUIRE_USER_SKILLS=1 强制）")
    else:
        entries = parse_manifest(manifest)
        missing = drift = 0
        for e in entries:
            target = e.get("target")
            if not target:
                continue
            t = Path(target)
            if not t.exists():
                missing += 1
                say(f"    MISSING: {e.get('id')}")
                continue
            actual = sha256_of(t)
            if e.get("sha256") and actual != e["sha256"].lower():
                drift += 1
                say(f"    DRIFT: {e.get('id')} (内容与 install 写入时不一致)")
        # ORPHAN：盘上有、manifest 不认识（上游已删但仍装着）。限本框架命名空间。
        orphan = 0
        manifest_ids = [e.get("id", "") for e in entries]
        if user_skills.is_dir():
            for d in sorted(user_skills.iterdir()):
                if not d.is_dir() or not namespace.match(d.name):
                    continue
                if (d / ".keep-local").exists():
                    continue  # 本地覆盖豁免
                if not any(i.startswith(f"skills/{d.name}/") for i in manifest_ids):
                    orphan += 1
                    say(f"    ORPHAN: {d.name} (已安装但不在 manifest 里)")
        if missing == drift == orphan == 0:
            say(f"  OK user-global content reconciled: {len(entries)} artifacts "
                f"(0 missing, 0 drift, 0 orphan)")
        else:
            say(f"  FAIL: user-global 未对账 —— {missing} missing, {drift} drifted, "
                f"{orphan} orphaned（重跑 install）")
            fail = 1

    # ── 3c. global 工具组已撤销 ────────────────────────────────────────────
    global_gone = True
    for pd in profile_dirs(dsh_home):
        patch = pd / "cordis.patch.yml"
        if patch.is_file():
            text = patch.read_text("utf-8", "replace")
            active = [ln for ln in text.splitlines() if not ln.lstrip().startswith("#")]
            if any(WITHDRAWN_ROW in ln for ln in active):
                say(f"  FAIL: profile {pd.name} 仍带 {WITHDRAWN_ROW} —— 重跑 install")
                global_gone = False
                fail = 1
        if (pd / "plugins" / "re-framework").exists():
            say(f"  FAIL: profile {pd.name} 仍有 plugins/re-framework —— 重跑 install")
            global_gone = False
            fail = 1
    if global_gone:
        say("  OK global tool group withdrawn (tools live on the re-framework preset only)")

    # home 级 patch 是合法 DSH 层：判据是"是否还带我们那条 row"，不是"文件是否存在"。
    home_patch = dsh_home / "cordis.patch.yml"
    patch_layer = repo / "dsh" / "scripts" / "patch_layer.py"
    if home_patch.is_file():
        if not patch_layer.is_file():
            say(f"  FAIL: 缺 patch 层原语 {patch_layer}，无法判定 home patch 的 row")
            fail = 1
        else:
            proc = subprocess.run([sys.executable, str(patch_layer), "--has-row",
                                   str(home_patch), "--row-id", WITHDRAWN_ROW],
                                  capture_output=True, text=True)
            rc = proc.returncode
            if rc == 0:
                say(f"  FAIL: {home_patch} 仍带 {WITHDRAWN_ROW} —— 重跑 install")
                fail = 1
            elif rc == 1:
                say("  OK home-level patch layer exists without our row (legal; other rows untouched)")
            else:
                say(f"  FAIL: 无法检查 {home_patch}（patch_layer.py exit {rc}）")
                say(f"        {(proc.stderr or proc.stdout).strip()[:200]}")
                fail = 1
    else:
        say("  OK no home-level patch layer (nothing to withdraw)")

    return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main())
