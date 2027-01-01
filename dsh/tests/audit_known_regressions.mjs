/**
 * audit_known_regressions.mjs — 已修缺陷的回归门禁（fail-closed）。
 *
 * 每条都是本仓库**曾经真实发生**过的失效（DSH 上游漂移、插件竞态、安装器缺陷）。
 * 修完之后如果只靠人记住，下一次改动很容易悄悄退回去；这里把每条变成可执行断言：
 *
 *   absent  — 某个**错误的**写法/配置不得再出现（回归 = 重新出现）
 *   present — 某个**正确的**写法必须在（回归 = 被删掉或改写）
 *
 * 另含**版本一致性**检查：spec §3 的 Anchorlaw 引用基线必须与 persona、README、
 * AGENTS、ref-maintain 同步（2026-11-27 的教训：persona 曾停留在 v0.24）。
 *
 * 结构/文本级判据在本文件；行为级判据在 test_*.py / test_*.mjs 里（两边互补）。
 *
 * 生命周期（2026-12-17）：守卫账本有上限 `GUARD_BUDGET`（新增前先退役过时的）与复核期限
 * `REVIEW_BY`（到期 fail-closed，强制全表复核）。退役标准：已被现有 fail-closed 门禁覆盖，
 * 或该事故已不可能再复现（宿主已删除对应机制）。

 *
 * 用法: node audit_known_regressions.mjs [repoRoot]
 * 退出码: 0 全绿 / 1 有回归 / 2 守卫文件缺失（无法判定 = fail-closed）
 */
import { readFileSync, existsSync } from 'node:fs'
import { join, dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const REPO = process.argv[2] ?? resolve(HERE, '..', '..')

/** 每条守卫：why 记录它从哪次事故来，避免"清理注释"时顺手把判据删掉。 */
const GUARDS = [
  // ── DSH 上游漂移（2026-09-09 / 10-10 / 10-17 / 10-24）──────────────────
  { id: 'backgroundMode-key', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: 'backgroundMode',
    why: '2026-10-17 dsh-tool-subagent 已移除该键；Schemastery 静默忽略 → 死配置' },
  { id: 'engines-dsh-declared', kind: 'present', file: 'dsh/package.json', needle: '">=0.2.0 <0.5.0"',
    why: '兼容性必须由 engines.dsh fail-closed 判定；2026-12-23 起区间放宽到 <0.5.0（0.4.0-alpha.1 验过；<0.4.0 只靠 prerelease 放过 alpha，0.4 稳定版会被整包拒绝）' },
  { id: 'minimal-rows-time-context', kind: 'present', file: 'dsh/cordis.patch.yml', needle: "'@deepseek-ai/dsh-time-context'",
    why: '2026-12-12 最小必要判定：0 个工具、只注入时间上下文，服务于 Anchorlaw §5.3 staleness 与版本/CVE 时间线——方法论能力，保留' },
  { id: 'minimal-rows-no-schedule', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: "'@deepseek-ai/dsh-tool-schedule'",
    why: '2026-12-12 最小必要判定：4 个定时任务工具；RE 长跑由 background job 承担，不属方法论能力 → 不声明' },
  { id: 'minimal-rows-no-cordis-introspect', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: "'@deepseek-ai/dsh-tool-cordis'",
    why: '2026-12-12 最小必要判定：cordis_inspect 只在维护本 bundle 时有用，维护会话可直接用 CLI → 不为偶尔场景付每请求成本' },
  { id: 'minimal-rows-no-document', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: "'@deepseek-ai/dsh-tool-document'",
    why: '2026-12-12 最小必要判定：docx/pptx/xlsx 渲染转换；本框架产物是 .md/.yaml，需要 Office 时有按需加载的 office 技能 → 不声明' },
  { id: 'preset-no-external-agent-bridges', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: 'subagent_claude_code',
    why: '2026-12-12 用户拍板：claude-code 桥永久禁止（该厂商产业链在模型与 CC 工具上有多次不可信记录）；契约层不声明，使用者自行接回则产物自负其责' },
  { id: 'contract-guard-covers-apply-patch', kind: 'present', file: 'dsh/plugins/re-framework-tools.js', needle: "'apply_patch'",
    why: '2026-12-15：apply_patch 是 DSH 多文件改动的首选工具，原先 GUARDED_TOOLS 只含 write/edit → R1/R3/R5 全可绕；守卫必须覆盖它' },
  { id: 'preset-no-codex-bridge', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: 'subagent_codex',
    why: '2026-12-12 用户拍板：codex 桥不可验证即默认关闭，不设引入门槛；用户执意在自己 profile 里打开，本框架不阻塞（产物自负其责）。本清单只保证 bundle 自身不声明它' },
  { id: 'preset-tool-registry-native', kind: 'present', file: 'dsh/cordis.patch.yml', needle: "'@deepseek-ai/dsh-tool-registry-native'",
    why: '2026-12-29 DSH 0.4.1-alpha.1：session-modes 让 Web/Desktop/sdk-preset/headless 默认 PTC；不声明 registry 行的自定义 preset 继承宿主根（headless 为 ptc）→ 工具全变 run_code；显式 native 行固定直接工具面' },
  { id: 'preset-tool-cua', kind: 'present', file: 'dsh/cordis.patch.yml', needle: "'@deepseek-ai/dsh-tool-cua'",
    why: '2027-01-01 DSH 3563c0d4a6（2026-12-29，alpha.1/alpha.2 均在）：CUA 工具由宿主全局注册改为每个 Agent preset 自挂 tool-cua 行；官方 standard/ptc 均有，漏抄则 RE-Framework 会话丢失 CUA 工具面（native 根用 exposedTool: cua_run_code）' },
  // ── 宿主 0.3.0-rc.4（master）移除 workflow / ralph 工具（2026-12-17）──────────
  // ── preset 行取舍：用户定位判定（2026-12-12），不是「技术上都行」──────────
  // 宿主 0.3 的 standard preset 有 6 个新工具行；只有 4 个属于本框架的方法论
  // 工作台（时间上下文 / 日程 / 组合内省 / 文档），另两个是宿主自身的插件运维能力。
  { id: 'preset-no-plugin-manager-tools', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: '@deepseek-ai/dsh-plugin-manager/tools',
    why: '用户定位判定（2026-12-12）：插件管理属宿主运维能力，不是 RE/Anchorlaw 的方法论能力；且 base 已挂载，重复声明只增耦合' },
  { id: 'preset-no-plugin-market-tools', kind: 'absent', file: 'dsh/cordis.patch.yml', needle: '@deepseek-ai/dsh-plugin-market/tools',
    why: '用户定位判定（2026-12-12）：插件市场同上；它由各 app 的宿主组合挂载，不属 preset 职责；要加回须人类重新拍板' },

  // ── 插件：issue #4 的注入竞态、解释器回退、晚发布服务 ────────────────────
  { id: 'plugin-inject-subprocess', kind: 'present', file: 'dsh/plugins/re-framework-tools.js', needle: "inject = ['tools', 'subprocess']",
    why: 'issue #4：apply() 缺 subprocess 即早退，Cordis 不保证服务就绪 → ref_* 工具静默不注册' },
  { id: 'plugin-python3-fallback', kind: 'present', file: 'dsh/plugins/re-framework-tools.js', needle: "'python', 'python3'",
    why: 'issue #4：麒麟等发行版只有 python3，硬编码 python 会让 ref_* 工具全失效' },
  { id: 'plugin-optional-call-time', kind: 'present', file: 'dsh/plugins/re-framework-tools.js', needle: 'skillsOf',
    why: 'Anchorlaw 0.26.2 / issue #4：可选服务在 apply() 一次性捕获会把"晚发布"固化成永久降级' },

  // ── 安装器：desktop 直装 / 无 BOM / EAP / patch 层 ───────────────────────
  { id: 'desktop-profile-branch', kind: 'present', file: 'dsh/scripts/install.ps1', needle: "-ieq 'desktop'",
    why: '2026-11-13 CLI 按名字拒绝 desktop profile；install.ps1 必须自带直写分支' },
  { id: 'installer-no-bom', kind: 'present', file: 'dsh/scripts/install.ps1', needle: 'UTF8Encoding($false)',
    why: 'PS 5.1 的 Set-Content -Encoding UTF8 会写 BOM；DSH 裸 JSON.parse 会 REQUEST_EXTENSION' },
  { id: 'installer-eap-continue', kind: 'present', file: 'dsh/scripts/install.ps1', needle: 'Invoke-Native',
    why: '原生命令 stderr 在 Stop 下会变终止错误（Node ≥22 警告）；必须只按退出码判定' },
  { id: 'installer-patch-layer', kind: 'present', file: 'dsh/scripts/install.ps1', needle: 'patch_layer.py',
    why: 'home/profile patch 是合法层；只能 row 级摘除，绝不整文件删除（PR #2 / 2026-09-18）' },

  // ── 门禁：asar 运行时 / parseEntryYaml / 零覆盖 ──────────────────────────
  { id: 'selfcheck-asar-runtime', kind: 'present', file: 'dsh/scripts/selfcheck.ps1', needle: 'ELECTRON_RUN_AS_NODE',
    why: '2026-11-13 普通 Node 的 fs 读不到 app.asar；Desktop 布局必须换运行时' },
  { id: 'gate-parse-entry-yaml', kind: 'present', file: 'dsh/tests/audit_preset_rows.mjs', needle: 'parseEntryYaml',
    why: '2026-11-17 DSH 0.2.2-rc.3 起 include 不再导出 entryListSchema' },
  { id: 'gate-zero-row-fails', kind: 'present', file: 'dsh/tests/audit_preset_rows.mjs', needle: 'NO SCAN',
    why: '2026-11-27 Anchorlaw 0.26.2：解析 0 行却报绿 = 假绿；零覆盖必须 fail-closed' },
  { id: 'spec-equivalence-ladder', kind: 'present', file: 'spec/engineering-framework-v2.md', needle: '### 5.8 等价性证据形态阶梯',
    why: '2026-11-28 Portable-Knowledge P03 晋升 spec §5.8；删除即回退到只用行数/计数命名的弱证据' },
  { id: 'prompt-gate-parse-entry-yaml', kind: 'present', file: 'dsh/tests/audit_prompt_variables.mjs', needle: 'parseEntryYaml',
    why: '同 gate-parse-entry-yaml（变量门禁共享同一解析器）' },
  { id: 'spec-component-map', kind: 'present', file: 'spec/engineering-framework-v2.md', needle: '### 5.9 组件图（component map',
    why: '2026-12-17 v2.0：主会话常设职责=组件分解，机读组件图在 §5.9；删除即回退到无结构规划' },
  { id: 'spec-execution-model-subagent-implementation', kind: 'present', file: 'spec/engineering-framework-v2.md', needle: '| 编程 · 实现（写码/重构） | swe | **subagent 为主** |',
    why: '2026-12-17 v2.0 执行模型重开：实现 subagent 为主 / 验证主会话为主（2026-08-08 旧规则撤销）' },
  { id: 'target-modules-g10-components', kind: 'present', file: 'scripts/target_modules.py', needle: 'G10: component map (spec §5.9)',
    why: '2026-12-17 v2.0：组件图 G10 fail-closed 门禁' },

  // ── POSIX 自检（2026-12-05：主力宿主迁 Linux，pwsh 不再是前提）──────────────
  // 判据是「bash 门禁与 ps1 门禁**同一批脚本、同一套 fail-closed 契约**」，而不是
  // 「有这么一个文件」——少挂一段就会变成"Linux 上绿、Windows 上红"的分叉。
  { id: 'posix-gate-manifest', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'test_manifest.py',
    why: '2026-12-05 Linux 主力化：bash 八段必须与 ps1 同源，缺段即门禁分叉' },
  { id: 'posix-gate-plugin-schema', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'check_plugin_schema.mjs',
    why: '同 posix-gate-manifest（2026-08-13 插件 schema 事故的判据不能只在 pwsh 侧存在）' },
  { id: 'posix-gate-preset-rows', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'audit_preset_rows.mjs',
    why: '同 posix-gate-manifest（2026-09-09 改名 / 2026-09-23 载体迁移事故）' },
  { id: 'posix-gate-prompt-vars', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'audit_prompt_variables.mjs',
    why: '同 posix-gate-manifest（2026-10-10 {{cwd}} 事故）' },
  { id: 'posix-gate-fixtures', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'test_portable_index.py',
    why: '同 posix-gate-manifest（第 7 段 fixture 组的代表项）' },
  { id: 'posix-gate-regressions', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'audit_known_regressions.mjs',
    why: '同 posix-gate-manifest（第 8 段：已修缺陷必须两侧都复断言）' },
  { id: 'posix-gate-fail-closed', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'DSH_SKIP_PRESET_AUDIT',
    why: 'fail-closed 契约必须保留显式缺口开关；把 exit 2 当通过 = 重演"静默变绿"' },
  { id: 'posix-gate-asar-runtime', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: 'ELECTRON_RUN_AS_NODE',
    why: 'Desktop/asar 布局下普通 Node 的 fs 读不到 app.asar；bash 侧同样要换运行时' },
  { id: 'posix-installed-checker', kind: 'present', file: 'dsh/scripts/check_installed.py', needle: 'DSH_REQUIRE_USER_SKILLS',
    why: '第 3 段在 Linux 上要能区分"bundle-only 部署（合法 WARN）"与"该装有却没装（FAIL）"' },
  { id: 'selfcheck-sh-no-pwsh', kind: 'absent', file: 'dsh/scripts/selfcheck.sh', needle: 'pwsh ',
    why: '2026-12-05：bash 门禁不得回退成 pwsh 的包装器（那等于没补）' },
  { id: 'gitattributes-shell-lf', kind: 'present', file: '.gitattributes', needle: '*.sh text eol=lf',
    why: '2026-12-05：CRLF 的 .sh 在 Linux 上 bad interpreter: ^M；shell 门禁必须钉 LF' },
  { id: 'posix-install-refuses-on-gate', kind: 'present', file: 'dsh/scripts/install.sh', needle: 'refusing to install',
    why: '2026-12-05：安装器必须先跑行/变量门禁并在不过时中止——坏 preset 装得进去、只会在建会话时炸（2026-09-23 / 2026-10-10）' },
  { id: 'posix-install-dry-run', kind: 'present', file: 'dsh/scripts/install.sh', needle: 'DRY_RUN=1',
    why: 'POSIX 安装器必须能在不写盘的前提下自证（只读门禁照跑、写操作只打印）' },
  { id: 'posix-install-manifest', kind: 'present', file: 'dsh/scripts/install.sh', needle: '.re-framework-manifest.yaml',
    why: '安装产物必须有身份（sha256 清单），否则 selfcheck 第 [3] 段只能数目录 = 静默变绿' },
  { id: 'posix-shared-layout-lib', kind: 'present', file: 'dsh/scripts/selfcheck.sh', needle: '_layout.sh',
    why: '2026-12-05：布局判据与门禁执行器必须与 install.sh 共用一份（各写一份必然漂移）' },

]

const failures = []
const skipped = []

for (const guard of GUARDS) {
  const path = join(REPO, guard.file)
  if (!existsSync(path)) {
    skipped.push(`${guard.id}: 守卫文件缺失 ${guard.file}`)
    continue
  }
  const text = readFileSync(path, 'utf8')
  // `absent` judges only ACTIVE lines: comments that explain why the construct was
  // removed are allowed (and valuable), so a comment must not count as a regression.
  const found = guard.kind === 'absent'
    ? text.split(/\r?\n/).some(line => !line.trimStart().startsWith('#') && line.includes(guard.needle))
    : text.includes(guard.needle)
  const ok = guard.kind === 'absent' ? !found : found
  if (!ok) failures.push(guard)
}

// ── 版本一致性：spec §3 基线必须与 persona / README / AGENTS / ref-maintain 同步 ──
function checkReferenceAlignment() {
  const specPath = join(REPO, 'spec', 'engineering-framework-v2.md')
  if (!existsSync(specPath)) return
  const spec = readFileSync(specPath, 'utf8')
  const m = /当前引用基线：\*\*Anchorlaw (v\d+\.\d+\.\d+)\*\*/.exec(spec)
  if (!m) return
  const baseline = m[1]
  const anchors = [
    'dsh/cordis.patch.yml',
    'README.md',
    'README_EN.md',
    'AGENTS.md',
    'dsh/skills/ref-maintain/SKILL.md',
  ]
  for (const rel of anchors) {
    const path = join(REPO, rel)
    if (!existsSync(path)) { skipped.push(`reference-alignment: 缺文件 ${rel}`); continue }
    if (!readFileSync(path, 'utf8').includes(baseline)) {
      failures.push({
        id: `reference-alignment:${rel}`,
        kind: 'present',
        file: rel,
        needle: `Anchorlaw ${baseline}`,
        why: `spec §3 基线为 ${baseline}，该文件仍引用旧版本（persona 曾停留在 v0.24 的同类漂移）`,
      })
    }
  }
}

checkReferenceAlignment()

// ── 守卫生命周期（2026-12-17 加入）：预算 + 复核期限 ────────────────────────
// 防止回归守卫无限期积累：条目数不得超过 GUARD_BUDGET（新增前先退役过时条目）；
// 到 REVIEW_BY 之后本门禁 fail-closed，强制对整本账做一次复核——
// 删过时条目（被现有门禁覆盖 / 已不可能复现），余下的写明保留理由并上调日期。
const GUARD_BUDGET = 44
const REVIEW_BY = '2027-06-17'

if (GUARDS.length > GUARD_BUDGET) {
  failures.push({
    id: 'guard-budget', kind: 'present', file: 'dsh/tests/audit_known_regressions.mjs', needle: 'GUARD_BUDGET',
    message: `GUARDS.length=${GUARDS.length} > GUARD_BUDGET=${GUARD_BUDGET} —— 超预算：新增守卫前先退役过时的（被现有门禁覆盖 / 不再可能复现的）`,
    why: '回归守卫账本必须有上限，否则无限积累',
  })
}
if (Date.parse(new Date().toISOString().slice(0, 10)) > Date.parse(REVIEW_BY)) {
  failures.push({
    id: 'guard-review-due', kind: 'present', file: 'dsh/tests/audit_known_regressions.mjs', needle: 'REVIEW_BY',
    message: `守卫账本已于 ${REVIEW_BY} 到期：复核 GUARDS —— 删过时条目，余下的写明理由并上调 REVIEW_BY`,
    why: '守卫不得无限期存在：到期强制复核',
  })
}

console.log(`  ${GUARDS.length + 1} known-regression guard(s) checked against ${REPO}`)
for (const s of skipped) console.log(`  SKIP  ${s}`)

if (failures.length === 0) {
  console.log('  All known regressions still fixed ✅')
  process.exit(skipped.length > 0 ? 2 : 0)
}

for (const f of failures) {
  const what = f.message ?? (f.kind === 'absent' ? `重新出现 "${f.needle}"` : `缺少 "${f.needle}"`)
  console.log(`  REGRESS  ${f.id}`)
  console.log(`           ${f.file ? f.file + ': ' : ''}${what}`)
  if (f.why) console.log(`           why: ${f.why}`)
}
console.log(`\n  ${failures.length} known regression(s) ❌`)
process.exit(1)
