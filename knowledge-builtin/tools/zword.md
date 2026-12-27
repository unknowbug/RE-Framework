---
title: zword — 逆向反编译引擎（推荐执行点）
status: candidate
summary: Rust 反编译引擎 + MCP；默认推荐执行点，回退 Ghidra/IDA
module: re-binary
kind: tool
source: 工具自报
---

# zword — 逆向反编译引擎（推荐执行点，候选）

> **类型**：工具知识（推荐面）｜**状态**：candidate｜**评估日期**：2026-12-27
> **来源**：<https://github.com/sai2fast/zword>（Rust，Apache-2.0，v0.2.6）；自报评估见 README / `benchmarks/`
> **定位**：`re-binary` 域的默认反编译执行点（推荐，非强制）；不可用/不支持 → 回落 Ghidra/IDA/手写脚本。

## 是什么

- Rust 写的反编译引擎 + **MCP 原生**（`zword-mcp`，stdio 或 loopback Streamable HTTP；配 `--tools compact` 约 32KB 工具表，`all` 约 344KB；直接 19 个工具 + `discover_tools` 按需）。
- 覆盖：ELF/PE/Mach-O/Wasm/DEX/.NET（bytecode 档）、固件/容器（IPSW、kernelcache、dyld cache、APK、IPA、DMG、ISO、PS1/PS2/PS3/PS4、Xbox 等）。
- 接口语义（我们可引用的）：
  - `complete/partial` 状态 + `ir_status` / `graph.status`（与置信度正交——见 spec §5.11）；
  - 证据 = **指令地址 + 原始字节**；`named_by`（观察：symbol/export/RTTI/ObjC/Swift metadata）与 `name_inferred_from`（推断：如 helper_signature）**分开**；
  - 分页 pin：`binary_id` = 文件 SHA-256；`artifact_id`/`graph_artifact_id`/`sweep_id`；
  - 一调用一答：`find_string`→`decompile`（`decompile_rows` 内嵌）→`callers`/`callees`/`caller_args`/`xrefs`/`find_function`/`function_at`/`instructions_at`/`search_constants`/`read_class`；**单函数问题不需要 sweep**（`sweep` 只给“每个函数”的批量任务）。

## 自报评估（**source: 工具自报**，非我们的实测证据）

- 整二进制反编译：**39× faster than Ghidra 12.2**（5.2× faster than Borer；8 个二进制 60s）；CPU 42× 少；峰值内存 36× 少（never above 83 MiB）。机器 AMD Ryzen 9 9950X3D / WSL2，单核。
- 质量：**1229/1600** 反编译产物重编译后与原函数对拍通过（Ghidra 988 / Borer 922 / Kuna 779）——这是“产物可对拍验证”的现实样例。
- **它自己的边界**（`benchmarks/evidence-status.md`）：多 workload family 标 **Unranked**（Android/DEX、Apple 应用/缓存/固件、主机可执行）；“接受某种格式 ≠ 证明能完整恢复/更快”。

## 怎么接（再次说明是“引用面”，不内嵌）

1. **不常驻挂工具面**（+32KB tool list）；在 `re-binary` 会话里按需启用 `zword-mcp`（stdio 或 loopback HTTP）。
2. 权限：`--import-root` 限制可打开文件（或 `--allow-path-open` 显式信任）；否则只能按 `binary_id` 访问已导入 store。
3. 我们技能的用法：`re-scout`/`re-lift`/`re-classify` 的「默认执行点（推荐）」= zword；证据引用指令地址+字节（`source` 纪律不变）；`partial` 不得当“完整”（absence is not proof）。

## 回退与反形态

- 不可用/不支持/`partial` 影响结论 → 回落 Ghidra/IDA；继续按我们的证据与审查纪律走。
- 不照搬它的「永不执行样本」总原则：不可信样本 → 只读/模拟器/隔离；合法授权样本保留动态 trace。
- 它自报数字不作为我们的证据（只能标 `source: 工具自报`）；要当证据得我们自己复测。
