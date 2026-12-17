---
name: swe-guide
description: 编程领域入口指引（swe）——常规开发/验证/审查任务的起点：路由到 Anchorlaw 的 anchor.* skill 集与 CLI，零复制；本 skill 只指路不复制协议正文
whenToUse: 任务是编程类（编写/修改/审查代码、协议设计、常规开发、测试）且非逆向时——入口指引路由到 Anchorlaw anchor.* 技能集（零复制）
---

# swe.guide — 编程领域入口（L0, inline）

> Module: swe
> Layer: L0 (Concepts) — 入口指引
> Execution: inline
> 协议正文不在此处——引用 [Anchorlaw v0.28.6](https://github.com/unknowbug/anchorlaw)，单一事实源。

## 触发场景

任务是编程类（编写/修改/审查代码、协议设计、常规开发、测试），且不是 re-binary / re-code 逆向任务。

## 使用方式

本模块**不复制 Anchorlaw 实现**，通过两种方式引用：

### 执行模式（spec §4.1/§4.2）：实现 → subagent 为主，验证/验收 → 主会话为主

- **实现（写码/重构）→ subagent 为主**：每个 Worker 一份 Work Order（组件范围 + 验收判据 + 可写范围），在自己的上下文里完成「写→编译→运行→调试→自检」（§4.4 自检清单），交付产物 + 自测记录。
- **验证/验收 → 主会话为主**：按预置的验收判据独立编译 / 运行 / 对拍 / 复核（实现与验收分离：验收只依据判据与可复现结果）。
- **结构规划 → 主会话**：**组件图**（组件分解、职责、契约、不变量、产物落点、Work Order 分配）见 spec §5.9（`target-modules.yaml` 的 `components[]`）。
- **小改**（单文件、单函数）主会话可直接做——委派开销大于收益时默认主会话做。
- 与逆向路径一致：逆向是 subagent 分析 + 主会话做组件分解/结构决策并执行命令；编程是 subagent 实现 + 主会话组件规划与验收。

### 语言支持（Anchorlaw v0.27 起）

Rust 已注册为**注释式语言**（仅注解提取；P1-P6 仍不映射，proc-macros 计划放弃）。`anchor.scan --lang rust` 只扫 `.rs`，不再把 `.cpp` 一并扫（v0.27.0 修正了 `--lang` 只判"是否 python"的旧行为）。

### 方式1: Anchorlaw skills（标注/扫描，主会话调用）

从 Anchorlaw 仓库 `.reasonix/skills/` 安装 anchor.* skill 集（`install_source` 或复制），主会话按场景调用：

| 场景 | 调用 anchor skill | 层/执行 |
|------|------------------|---------|
| 写/审 anchor 前语义速查 | `anchor.concepts` | L0, inline |
| 改完代码静态审查 | `anchor.scan` | L1, subprocess |
| scanner 疑似误报 | `anchor.challenge` | L1, inline |
| 实现/重构公开函数后写标注 | `anchor.write` | L2, **inline**（v0.8：主会话直接写） |
| 添加 anchor 后 / CI 失败验证 | `anchor.test` | L2, **inline**（v0.8：主会话直接跑） |
| 运行时失败 / 噪声卡积压 | `anchor.noise` | L3, inline |
| 不可独立编译（RE 场景） | `anchor.degrade` | L2, subprocess |
| 规范起草（流水线 stage 1） | `anchor.scout` | 角色, subprocess |
| 模块实施（流水线 stage 3，Worker） | `anchor.worker` | 角色, subprocess |
| 审查角色（五触发点 + 隔离验收） | `anchor.judge` | 角色, subprocess |

> **流水线（Anchorlaw v0.10-0.15）**：编程是**构造型**——Judge 驱动四段流水线：`input contract（已确认需求 + 技术约束规范 v0.14，架构设计在 stage 1 产出）→ implementation spec（Scout 起草）→ implementation plan → parallel implementation（Worker 并行）→ delivery`；每段以 Judge 点头终止。**域收窄（v0.13，保留于 v0.20）**：该构造性声明仅限 input-contract 域（§11 audit 注册）；**逆向工程明确域外**（探索型）；混合探索-构造任务按 §16.1 input-contract 确认标准（v0.14 泛化为语义收敛，协议中立）——探索部分未收敛不得进入流水线，只为行为模型已稳定的确定子部分调用。**C-gate halted escalation（v0.15）**：同一验收判据 3 次未满足 → 流水线完全 halt，Judge 提交报告给人类裁决（无 Judge 预分类）。
> **执行模式（Anchorlaw v0.28.6 §15.1/§15.3 对齐）**：`anchor.write`/`anchor.test` 为 **inline**（收敛任务主会话直接做，与「验证/验收在主会话」一致）；`anchor.scan`/`anchor.degrade` 为 subprocess；Scout/Worker/Judge 为流水线角色（subprocess）——v0.10 起 Worker=模块实现（§15.1/§15.3），本框架与之一致（spec §4.1）。
> **角色（v0.10 恢复）**：`anchor.scout`/`anchor.worker` 在 v0.10 恢复为编程流水线角色（v0.8 曾移除）；`anchor.judge` 为审查角色。RE-Framework 侧用 `core.worker`/`core.judge` 承担宿主执行者职责。

### 方式2: Anchorlaw CLI（验证执行）

```bash
pip install anchorlaw anchorlaw-scanner     # 一次性安装
anchorlaw-scanner check src/                # 静态扫描（防御性模式/缺 anchor）
anchorlaw-scanner check src/ --lang cpp     # C++/Go/Java 注解提取（v0.17：注释类语言仅注解提取，P1-P6 不映射；头文件内 @anchor 注释）
# anchorlaw-scanner check src/ --lang go|java（v0.17 注释类语言注册，同 C++ 行注释形态）
# @anchor.test 运行 → anchorlaw test（详见 Anchorlaw 协议 §14.4 CLI Binding）
```

**扫描结果的级差（v0.28 起）**：
- `optional-import-guard` 是 **INFO 不是 P1**——`try: import …` + 仅捕获 `ImportError`/`ModuleNotFoundError` + 被保护块首句是 import + 体恰好 `pass`（§6.3，§12 challenge 被接受）。豁免**故意收窄**：其他异常、体里还有别的语句、或以非 import 开头，仍是 P1/ERROR。判级由 `anchor.scan` 做，本 skill 不自行判级。
- 扫描跳过生成目录（`build`/`dist`/`__pycache__`/`node_modules`/`.venv`/`venv`/`.git`）；报告里的「扫了 N 个文件」必须与真正解析的集合同源——分母混了陈旧副本时，结论按不可比处理（§6 + v0.28 证据：陈旧 `build/lib` 把自扫 ERR 从 4 读成 6）。
- **跳过判据只看相对分段**（v0.28.6）：项目落在点目录之下（如 `TMPDIR=/home/x/.openclaw/tmp`）**照样被扫**；只有 `.hidden.py`/`.hidden/` 这类相对分段命中才跳过。看到「0 findings」先确认分母不是 0——整树被跳过的扫描与「扫了但干净」在报告里必须能区分。
- 不可解析的文件是 **`PARSE_ERROR`（INFO）**，不是 P1（v0.28.6，同 v0.17 的 `SyntaxError` 处理）：工具自身的失败不计入 ERR。

## 产物

- 遵循 core.artifact（.artifacts/ + index.yaml）
- anchor 载体按 Anchorlaw §13 三语言等价：Python 装饰器 / TS JSDoc / C++ 行注释

## 便携检查项（P 规则，工具链/语言/性能）

- 构建 daemon/env 会吞参数（P21）；缓存/时间戳 ≠ 本次执行体（P22）；裁剪历史参数会丢必带项（P23）。
- 写入型工具 round-trip 丢注释（P24）；目录级 ignore 吃资产（P25）；路径/编码/CRLF 坑（P26）；PowerShell 语义坑（P27）。
- 整数位宽/符号/溢出（P28）；JSON 类型形态（P29）；文档可能先于源码失准（P30）。
- 跨 session 基准不可续推（P31）；bench 顺序效应（P32）；延迟/吞吐分母（P33）；并发度 = 调用方池宽（P34）。
- 明细与证据：`knowledge-builtin/portable/rules.md`（P21-P34）。

## 约束

- 本 skill 只指路；Anchorlaw 协议正文（anchor 语义/source 规则/staleness/噪声卡）一律引用原文。
- 与 core 关系：架构设计（core.plan）、审查门（core.judge）对本模块同样适用。
