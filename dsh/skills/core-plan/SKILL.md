---
name: core-plan
description: 架构设计（Phase 0 强制前置）——轻量/重量分档决策树、人工 HOOK 点、架构变更纪律；任何工程任务开始前必须先调用本 skill
whenToUse: 任何工程任务（re-binary / re-code / swe 所有模块）开始实际分析之前，Phase 0 强制前置——轻量/重量分档架构设计，未经用户确认架构不得开始分析
---

# core.plan — 架构设计（L0, inline）

> Spec: engineering-framework-v2.md §4 (Phase 0)
> Layer: L0 (Concepts) — 决策参考手册
> Execution: inline（主会话内执行，产出架构文档）

## 触发场景

任何工程任务（re-binary / re-code / swe 所有模块）开始实际分析**之前**，必须先过本 skill。

## 交接结论验证（Phase 0 前置，MUST；2026-08-21 吸收 CoreSwap 提案 3.4.1，对齐 Anchorlaw v1.0.0 §16.3）

接手交接文档（NEXT_SESSION/前次架构/台账）开工前：

1. **区分验证状态**：交接内容里的「机制方向/待查假设」类结论**不得当公理续推**——先标注每条前提的验证状态（已验证结论 / 机制方向 / 未验证假设）。
2. **廉价独立验证**：凡以**方向级结论**为前提开工前，MUST 跑一次**廉价独立验证（≤1 轮成本）**——实证：M14 方向错误绕圈一轮、M11 seed 错位三犯，共同根因是未验证假设跨会话边界升格为公理。
3. 验证结果落盘（证实 → 升标注；证伪 → supersession 记录，原文保留）。

## 决策树

```
用户给出任务
    │
    ├── 轻量判断: 单一函数/小范围/路径明确?
    │   └── YES → 轻量模式:
    │       1. 生成简版架构计划（≤3 个要点）
    │       2. 展示给用户确认
    │       3. 用户点头后直接执行
    │
    └── 重量判断: 多目标/大范围/目标模糊/类层次复杂?
        └── YES → 重量模式:
            1. 与用户讨论: 任务拆解 / 角色分配 / 并行策略 / 人工 HOOK 点
            2. 产出完整架构文档（见下）
            3. 用户批准后才开始执行
```

## 目标模块分解（Phase 0 必做，spec §5.7）

- **先推导再拆任务**：`python scripts/target_modules.py <project> derive [--hints <file>]`，把**目标程序自身的模块**（RTTI/命名空间/包/构建单元/区段）写进 `.artifacts/target-modules.yaml`；没有构建文件时用 hints，仍无证据的产物进 `unassigned/`（不猜）。
- **重量档**：架构文档第 3 节按模块组织（模块 id → 产物 → 验收判据），judge 预置按**模块**列（scope = `module:<id>` + revision）。
- **轻量档**：≤3 模块可 inline 写计划（模块 id + 一句话边界），但仍须 `derive` 出地图（哪怕单模块），否则产物无法归属。
- 模块 = **目标程序**的模块；框架的 core/re-binary/re-code/swe 是领域模块，两者不混用（index 的 `module` vs `target_module`）。
- 边界是假设：无证据进 `unassigned/`；边界变更走 `plan/apply`（升 revision，候选/确认回 draft，原状态记 journal）。

## 组件分解（组件图，spec §5.9，主会话常设职责）

- **组件（component）** = 模块内可独立命名、有职责、契约（provides/requires）与生命周期边界的结构单元；可以是类、结构体、数据对象、函数群、接口、协议状态机。证据不足标 `@anchor.idk`。
- Phase 0/规划阶段在主会话做组件分解：读 subagent 产物（class.yaml 等）→ 写 `.artifacts/target-modules.yaml` 各 module 的 `components[]`（machine-readable，模板 `templates/components.yaml`）：id/kind/职责/不变量/provides/requires/evidence/artifact_dirs/work_orders/status。
- 组件图是 **Work Order 的依据**（一个组件 = 一份或一组 Work Order）；`python scripts/target_modules.py <project> verify` 的 **G10** 校验组件图。
- 构造域（swe）内组件图对应 Anchorlaw stage 2 的 module breakdown（approved spec 之后、Worker 实现之前）。
- 设计理由（spec §5.10，Anchorlaw v1.0 §15.8 轻量映射）：构造域（swe）可选填 `boundaries` / `scope_paths` / `rationale` / `rationale_digest`；`rationale_digest` 存在时理由字段的变更须走阶段重审（Phase 0 / stage-1；摘要 = canonical JSON sha256）。逆向域（re-binary / re-code）不填 digest——组件结构随证据演化。

## 工作单预置（Phase 0，spec §4.6）

- 架构计划中的**每个子角色介入点**同时产出一个 Work Order（`templates/agent-work-order.yaml`）：`id`、`role`、`phase`、`scope`（module@revision 或 hypothesis）、`deliverables`、`acceptance`、`stop`。
- 委派名预置为 `<role>-<scope>`（如 `worker-mod-a`、`judge-mod-a@3`），保证同父唯一；执行阶段只按预置工作单派单，不临时改名/改范围。
- `write_scopes` 在计划阶段就排互斥（模块目录/`.bN`/`reviews/`）；**`index.yaml` 只由 Lead 写**，工作单一律 `index_update: false`。
- 计划中标记每个工作单是否需要 judge（`acceptance.requires_judge`），与 §4.5 的 judge 预置一一对应。
- Team 是可选：计划里写 `team.enabled: false`；只有模块分区 ≥4（带依赖）或长流水线才在计划阶段声明 Team 任务与 `blocked_by`。

## 架构文档模板

### 轻量（.investigations/000-架构设计/架构计划.md）

```markdown
---
编号: 000
任务: <一句话描述>
任务类型: <算法还原 | 协议分析 | 定位 | 重构 | 验证 | ...>
模式档位: 轻量
---
## 范围（含明确不做什么）
## 目标模块（spec §5.7：模块 id + 一句话边界；≤3 可 inline）
## 组件图（spec §5.9：组件 id/kind/职责/契约/证据/产物落点——机读在 target-modules.yaml 的 components[]）
## 任务拆解（子任务 → 预期产物）
## 验证方式
## judge 预置            # spec §4.5 执行强制链：计划阶段就排 judge 项
  - 模块验收 MUST（scope=module:<id>@<rev>，写 reviews/<rev>.md）
  - 收尾交付 MUST judge（三源核对）
  - 各阶段结论 candidate 授予 SHOULD judge
## fan-out 预置          # spec §4.5：多假设场景计划阶段排 fan-out 项
  - 判定树分叉 ≥2 互斥候选 MUST fan-out（.bN 并行），禁止主会话自推
## 知识库更新            # spec §4.5 第四条：每 Phase 末尾的知识库步骤标注产出者
  - 结论性 docs/discovered 写入: subagent 产出草稿（core.worker）+ 主会话应用验证
## 子角色介入点          # 强初始化 STEP 3：全部子角色介入时机预置，执行只核对不补排
  - scout: <机制未明勘探? 是/否 — 是则 Phase 1 勘探（管线地图）>
  - worker: <哪些子任务需要分析解读/代码交付>
  - fan-out: <潜在分叉点: 无 / 列举互斥假设>
  - judge: <收尾 MUST + candidate 授予 SHOULD>
  - knowledge: <结论性落盘 MUST subagent 产出>
```

### 重量（.investigations/000-架构设计/架构设计.md）

```markdown
---
编号: 000
任务: <一句话描述>
任务类型: <...>
模式档位: 重量
状态: 待批准
---
## 1. 全局视图（目标/范围/排除项）
## 2. 角色分配（scout/worker/judge × 子任务）
## 3. 任务拆解 & 依赖图（Phase → 任务 → 依赖）
## 3.5 组件图（spec §5.9：本节目录 components[] 摘要；机读在 target-modules.yaml）
## 4. 并行执行计划（第一波/第二波...）
## 5. 人工 HOOK 点（2026-12-12 收窄：仅 Phase 0 架构批准 + 循环内 Judge 严重分歧升级）
   - 入环前: 架构批准（一次性；未批准不进入分析）
   - 循环内: 仅在 Lead 与 Judge 严重分歧且阻塞推进时升级（附分歧描述 + 双方证据 + 建议裁决）
   - 不列为关卡: 重大方向变更 / fan-out 候选对比 / 每轮 confirmed
## 6. 风险 & 回退
## 7. judge 步骤预置          # spec §4.5：随计划排 judge 项，不是事后补
   - 节点: <模块 id> 验收 | MUST | scope=module:<id>@<rev> | 产出 reviews/<rev>.md
   - 节点: 收尾交付 | MUST | 三源核对（全局只有 G8 机械检查，不做全局语义审查）
## 8. fan-out 步骤预置         # spec §4.5：多假设分叉场景随计划排 fan-out 项
   - 节点: <分叉点> | 候选: <互斥假设 a/b/c> | .bN 并行 | 禁止主会话自推
## 9. 知识库更新               # spec §4.5 第四条：每 Phase 末尾知识库步骤标注产出者
   - 结论性 docs/discovered: subagent 产出草稿（core.worker）+ 主会话应用验证
## 10. 子角色介入点（全部预置，执行不临时起意）   # 强初始化 STEP 3
   - scout:  节点 <X> | 触发: 机制未明勘探 | 产物: .investigations 管线地图
   - worker: 节点 <Y> | 触发: 分析解读/代码交付 | 产物: .artifacts draft
   - fan-out: 节点 <Z> | 候选: <互斥假设 a/b/c> | MUST 并行 .bN
   - judge:  节点 <W> | 级别: MUST/SHOULD | 审查对象: <快照/git diff/验证记录>
   - knowledge: 节点 <V> | 结论性落盘 | subagent 产出 + 主会话应用验证
```

## 便携检查项（P 规则，Phase 0 设计判据用）

- 预登记判据写死**读法**（取哪列/哪档/边界归属）（P02）；等价性证据按 **整文件 sha > 多重集 > 行数/计数** 取强（P03；已入 spec §5.8）。
- 判据覆盖面失效 → 声明 VOID/降级，不把"没测到"写成"不存在"（P06）；跨 run 先做**同配置噪声基线**（P07）；口径换代旧基线**同口径复算**（P08）。
- 先修再发版：修后 ≡ 修前在噪声带内 + "臂变量生效"自证（P10）。
- 明细与证据：`knowledge-builtin/portable/rules.md`（P01-P40）。

## 约束

- **未经用户确认架构，不得开始实际分析。**
- 执行中发现架构不适用 → **暂停**，回本 skill 更新架构文档，不闷头跑偏。
- 小的方向微调（不改变依赖关系）不需要重新架构；新增范围/目标 → 必须重新评估。
- 探测路由（re-binary / re-code / swe）由 AGENTS.md 探测器完成；本 skill 只负责任务内架构。
