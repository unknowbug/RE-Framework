---
name: core-artifact
description: 产物落盘规范——.artifacts/（结果+index.yaml 主索引）与 .investigations/（思维链）的目录约定、schema 速查、索引更新纪律；产物不得只留在对话里
whenToUse: 任何产物需要落盘或索引时——.artifacts/（index.yaml 主索引 + 类/方法/函数产物）与 .investigations/（思维链）的规范与格式
---

# core.artifact — 产物落盘（L1, inline）

> Spec: engineering-framework-v2.md §1.2, §5
> Layer: L1 (Static) — 静态约定，审查产物格式时使用
> Execution: inline

## 触发场景

- worker/scout 产出分析结果需要落盘时
- judge 审查产物是否满足落盘契约时
- 任何"结果要不要写文件"的判断

## 目录约定

```
<project>/
├── .artifacts/
│   ├── target-modules.yaml       # 目标模块地图（spec §5.7，唯一事实源）
│   ├── target-modules.state.json # 守卫用机器态（脚本生成，禁手改）
│   ├── index.yaml                # 主索引（每条带 target_module / module_revision）
│   ├── modules/<id>/             # 产物按目标模块：classes/ functions/ xrefs/ conclusions/
│   │   └── reviews/<rev>.md      # judge 对该模块该修订的审查记录（G8）
│   ├── unassigned/               # 未分配桶（一等公民，允许长期存在；不硬塞）
│   ├── _migrations/<rev>/        # plan.json + journal.json + backup/
│   ├── _audit/guard.jsonl        # 契约守卫的拒绝/绕过审计
│   └── uncompilable_functions.yaml   # 降级声明（spec §5.5）
└── .investigations/              # 思维链（任务简报/假设/发现/结论）
    └── <任务>/
        ├── 任务.md
        ├── 假设*.md / 发现*.md
        ├── cmd-output/           # 命令委托的原始输出落盘（spec §4.3）
        │   └── <NNN>.txt
        └── 结论.md
```

> 旧项目的平铺目录（`classes/`、`functions/`、`cross_refs/`、`types/`）属遗留形态：`target_modules.py plan adopt-legacy` → `apply` 迁入 `unassigned/`，否则 G9 判红。

## 目标模块归属（spec §5.7）

1. **先有地图再落产物**：`python scripts/target_modules.py <project> derive [--hints <file>]` 从构建文件（package.json workspaces / Cargo workspace / pom modules）或显式 hints 推导模块；产物写 `.artifacts/modules/<id>/`。
2. **归属不明的产物进 `unassigned/`**（不猜、不硬塞）；G3 校验计数一致。
3. **索引**：`index.yaml` 条目带 `target_module: <id>|unassigned` 与 `module_revision`；`module` 字段仍表示领域模块（re-binary/re-code/swe）。
4. **修正**：边界/归属错 → `plan <action>`（reassign/split/merge/rename/demote/quarantine/adopt-legacy）→ `apply`；失败自动回滚；被移动产物的 `candidate|confirmed` 回 `draft`（原状态记 journal，评审绑定「模块+修订」）。
5. **门禁**：`verify` 跑 G1-G10（fail-closed）；`repair` 从磁盘重建 index/state。
6. **守卫（动作前拒绝）**：R1 写入未声明模块 → `REF_MODULE_UNDECLARED`；R3 无当前修订评审写 candidate/confirmed → `REF_REVIEW_MISSING`；R5 知识条目缺 front-matter → `REF_KB_FRONTMATTER`。自救开关 `REF_GUARD=off`（审计到 `_audit/guard.jsonl`，越界写入仍被门禁发现）。

## 产物契约（对齐 Anchorlaw §15.2）

每次 worker/scout/judge 产出必须同时满足：
1. **落盘**: 产物写入 `.artifacts/modules/<id>/` 或 `unassigned/`（或 `.investigations/`）
2. **索引（Lead 单写）**: 产出者可写 `index-entry.yaml` 片段（`ref_merge_index` 输入），但**不得写根 `index.yaml`**；Lead 负责合并（`entries` 加一行，带 `target_module` / `module_revision`）。子代理写根索引视为越权（spec §4.6）
3. **状态标记**: `status: draft | candidate`（AI 绝不写 confirmed）；**candidate 必须有该模块当前修订的 `reviews/<rev>.md`**（G8 / 守卫 R3）
4. **producer**: 产物带 `producer: {dsh_name, session_id, preset}`，与 Work Order 的委派身份一致（spec §4.6）

四者缺一 = 产物契约未满足，judge 驳回。

## schema 速查（完整版见 spec §5）

- **index.yaml**: `schema_version / project / module / entries[]`（entries 含 id/path/kind/status）
- **class.yaml**: `class_name / locator / status / members[] / methods[]`
- **method/function.yaml**: `name / locator / status / signature / return_type / anchor_path / uncertain_areas[] / dependencies[]`
- **xref.yaml**: `编号 / 状态 / 从 / 到 / 关系类型 / 证据`

locator 语言无关：虚拟地址（re-binary）/ 字节码偏移或类全名（re-code）。

## 约束

- 分析结果、思维链**不许只留在对话里**。
- 产物归属模块记录在 index.yaml 的 `module` 字段——模块卸载不影响已落盘产物。
- 删除/移动产物需用户确认（见 core.version）。

## 副作用边界与逆登记（spec §5.6，Anchorlaw v0.28.6 §9.8）

落盘动作本身可能是**副作用**，不只是"写出一个产物"。落盘时 MUST 判断并声明：

| 副作用类型 | 判据 | 要求 |
|---|---|---|
| **derived**（新命名产物 / 新临时目录） | 逆 = 恒等（丢弃即可） | 自动合规，无需登记 |
| **in-place**（覆盖既有日志 / **原地重建 `index.yaml`** / 改门控默认值 / 污染共享执行体） | 逆**非**恒等 | MUST 登记**可寻址的逆**（归档件路径 / 换标签后的新名 / env 还原记录）**或**显式不可逆声明及原因 |
| **界外**（写 `~/.dsh/`、生成运行环境、`.tmp`） | 宿主共享 / 无独占控制 | MUST 在产物内标注「界外副作用：<位置> \| 补偿：<动作或 idk>」 |

- **只登记不执行**：MUST NOT 自动回退——失败轮的产物是**更有价值的证据**。
- 逆指针是**独立字段**，MUST NOT 塞进 `@anchor.test` 的 `source=` 串（`source` 答"哪份记录支撑声称"，逆答"副作用如何被收容"）。
- 造一个**并不真正恢复**先前状态的逆，比诚实声明不可逆更糟（虚假声称，违反 §1.3）。
- **`index.yaml` 原地重建是高风险 in-place 副作用**：重建式写入会**静默丢弃白名单外字段**——重建前 MUST 先备份（`ref_merge_index` 已有冲突保护，但重建路径不止它一条）。
