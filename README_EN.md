# RE-Framework v3

> **A general engineering methodology framework for reverse engineering + programming.** DeepSeek Harness (DSH) is its only maintained host.
> Verification semantics reference [Anchorlaw Protocol v1.0.1](https://github.com/unknowbug/anchorlaw) (protocol reference; no implementation copied).

RE-Framework is not a prompt collection. It turns evidence-driven analysis and implementation into an executable flow: read the knowledge base → design the architecture → scout → analyze → verify → independent review → human confirmation → archive. The framework maintains itself: skills, preset, tools and self-checks live in this one repository, and every change must pass fail-closed gates.

## What is new in 3.0

**3.0.0 (protocol v2, 2026-12-17) is a major structural release**, with two changes:

> Two version lines — keep them apart: **release 3.0.0** (framework generation 3) and **protocol v2.0** (`spec/engineering-framework-v2.md`). The protocol number counts structural changes independently — protocol v1 belongs to the 2.x era; this structural revision moved it to v2. They do not move in lockstep.

### 1. The execution model returns to subagent-led implementation

| Stage | Executor |
|-------|----------|
| Implementation (writing / refactoring code) | **subagent-led**: a Worker gets a Work Order (component scope + acceptance criteria + write scope) and runs write→compile→run→debug→self-check in its own context |
| Verification / acceptance | **main-session-led**: independent compile / run / cross-check against the preset criteria |
| Structural planning | **main session**: component decomposition and structural planning (below) |
| Review | subagent (core-judge) |

In a sense this is a **return**: in the original v2 design, Phase 2 implementation work was done by worker subagents; the 2026-08-08 commit `eeebff9` moved swe to "main-session-led / subagents only for isolated review" because the host of that time (Reasonix) gave subagents no shell or compile loop — that was a **trade-off forced by the host**, not a methodological conclusion. On DSH, subagents share the preset and tools with the main session and can run their own compile/run/debug loop, so the premise no longer holds. 3.0 restores subagent-led implementation and aligns with Anchorlaw §15.1/§15.3 (Worker = module implementation, since v0.10). Small edits (one file, one function) remain a direct main-session task.

### 2. Component-oriented design

The object-oriented decomposition is generalised into **component-oriented** design: a **component** is a structural unit inside a module with a name, a responsibility, contracts (`provides`/`requires`) and a lifecycle boundary; it does not bind you to class/inheritance — it can be a class, a struct, a data object, a function group, an interface or a protocol state machine.

```
target module (§5.7)  →  component (§5.9)  →  artifact / code / knowledge placement  →  Work Order  →  acceptance
```

- **Forward engineering (swe)**: the component map is Anchorlaw stage 2's module breakdown, written by the main session after the spec is approved.
- **Reverse engineering (re-binary / re-code)**: the main session builds the component map as well (structural decisions); the evidence comes from subagent artifacts — class.yaml / dependency graphs (re-classify / recode-classmap); raw data interpretation stays with subagents.
- **Machine-readable**: `components[]` under each module in `.artifacts/target-modules.yaml` (template `templates/components.yaml`); fields `id / kind / responsibility / invariants / provides / requires / lifecycle / evidence{status,refs} / artifact_dirs / work_orders / status`. `python scripts/target_modules.py <project> verify` gate **G10** validates it fail-closed.

## What it prevents

| Common failure | Constraint |
|---|---|
| Conclusions live only in chat and are lost | Artifacts must land in `.artifacts/` / `.investigations/`, with the index updated |
| AI self-evaluates and bad conclusions get promoted | `confirmed` is granted only by a human; judge reviews independently |
| Competing hypotheses are reasoned in one head | Mutually exclusive hypotheses MUST fan-out; branches stay isolated with `.bN` candidates |
| Big projects pile artifacts by "domain" | Artifacts/code/knowledge are partitioned by the **target program's own modules** (spec §5.7) |
| Subagents are anonymous and untraceable | Work Order contract + DSH name + `producer` (spec §4.6) |
| Line counts masquerade as "equivalence" | Equivalence evidence ladder E1/E2/E3 (spec §5.8) |
| The same failure returns | Error ledger first + 273 field cases + a known-regressions gate |

## Core mechanics

- **Evidence first**: `@anchor.test` needs a traceable source (trace/memory/probe); static inference goes to `@anchor.idk`.
- **Execution model (3.0)**: implementation (writing/refactoring code) → subagent-led; verification/acceptance → main session; the main session's standing duty is **component decomposition and structural planning**.
- **Component-oriented**: a module is decomposed into components (responsibility / contracts / invariants / evidence / artifact placement), machine-readable in `components[]` of `target-modules.yaml` (§5.9, gate G10).
- **Enforced chain**: judge (before confirmation / pivot / delivery), scout (mechanism unknown), fan-out (≥2 exclusive hypotheses), knowledge (conclusion persistence) — planned up front, only checked during execution.
- **Target modularity**: modules come from build files/RTTI/namespaces; artifacts, code and knowledge are placed per target module; corrections go plan→apply→rollback.
- **Collaboration contract**: every delegation carries a Work Order; the Lead is the only root-index writer; task completion ≠ conclusion confirmation.
- **Knowledge growth**: the error ledger outranks correct conclusions; `knowledge-builtin/portable/` holds 273 field cases and 40 distilled rules.

## Quick start (DSH)

Prerequisites: Python 3.x; Node.js ≥ 24.22.3 (a DSH requirement).

```bash
# 1. Install/sync: bundle → every profile, 17 skills → user-global
bash dsh/scripts/install.sh      # POSIX (Linux/macOS, the primary host)
pwsh dsh/scripts/install.ps1     # Windows

# 2. Self-check (eight sections, must be green) — one entry point per platform
bash dsh/scripts/selfcheck.sh      # POSIX (Linux/macOS, the primary host)
pwsh dsh/scripts/selfcheck.ps1     # Windows

# 3. Open a session in any project (ref-* skills load in any preset)
#    Pick the re-framework preset when you want the full workbench persona
```

DSH Desktop (Electron / `app.asar`) is covered by the same install; restart Desktop and choose RE-Framework in a new session. See [dsh/README.md](dsh/README.md).

## Install from the DSH plugin market

RE-Framework is packaged as a DSH bundle: the repository-root `package.json` declares `dsh.bundle.patch`.

```powershell
# Source install (available through Plugin Hub now; requires DSH >= 0.2.0)
dsh plugin --profile web add github:unknowbug/RE-Framework

# npm install (latest on npm is 2.20.0; 3.0.0 waits for the npm account to recover)
dsh plugin --profile web add @unknowerror/dsh-re-framework
```

- **Plugin Hub category**: Skills & Agents (agent) → subagents / skill packs; not Development & Operations.
- **Compatibility**: DSH `>=0.2.0 <0.5.0`; the same bundle works in Desktop and CLI; restart and open a new session after install.
- **Permissions**: workspace file read/write, subprocess (python scripts), subagent tools; no network requests, no credentials outside the workspace.
- **License**: MITNC-1.0 (MIT + NO CLAUDE; see [LICENSE](LICENSE)).

## Architecture

```
RE-Framework/
├── AGENTS.md                  # DSH-first index (auto-loaded entry)
├── package.json               # DSH bundle entry (Plugin Hub / npm packaging)
├── LICENSE                    # MITNC-1.0
├── spec/                      # Framework protocol (§1-§9; §4.6 contract, §5.7 modules, §5.8 evidence ladder, §5.9 component map)
├── dsh/                       # DSH host adaptation (the only maintained area)
│   ├── skills/                # 17 ref-* skills (single source of truth)
│   ├── SKILL-MAP.md           # DSH detector: init / routing / Phase 0-3
│   ├── plugins/               # 3 ref_* tools + contract guard (R1/R3/R5)
│   ├── cordis.patch.yml       # agent preset declaration (bundle-patch carrier)
│   ├── scripts/               # install / selfcheck / patch_layer / target_modules
│   └── tests/                 # row/variable/regression/work-order/portable/guard tests
├── templates/                 # Artifact schemas + agent-work-order.yaml + components.yaml
├── knowledge-builtin/         # Built-in knowledge; portable/ = 273 field cases + rules.md
├── scripts/                   # merge_index.py / absorb_portable_knowledge.py
├── CHANGELOG.md / CHANGELOG_EN.md   # Release history (README no longer carries it)
└── archive/reasonix/          # Reasonix host format archive (read-only)
```

## Modules and skills

| Module | Skills (kebab names) | Entry |
|---|---|---|
| core | `core-plan` `core-artifact` `core-knowledge` `core-version` `core-fanout` `core-worker` `core-judge` | every task |
| re-binary | `re-scout` `re-lift` `re-classify` `re-trace` | binaries/assembly/IDA/Ghidra/vtable/RTTI |
| re-code | `recode-scout` `recode-deobfuscate` `recode-classmap` `recode-behavior` | bytecode/source/deobfuscation/mods |
| swe | `swe-guide` → Anchorlaw `anchor-*` | write/modify/review code, tests |
| maintenance | `ref-maintain` | maintain this DSH adaptation |

17 skills in total; the `re-framework` preset adds three `ref_*` tools (status / merge_index / init) and the contract guard. Skills are visible to any preset session; tools exist only inside the re-framework preset.

## Document map

| Question | Read |
|---|---|
| Framework rules (iron rules/workflow/artifacts/knowledge/versioning; **protocol v2.0**) | [spec/engineering-framework-v2.md](spec/engineering-framework-v2.md) |
| DSH maintenance (install/self-check/preset/Desktop) | [dsh/AGENTS.md](dsh/AGENTS.md) |
| How a session starts and routes | [dsh/SKILL-MAP.md](dsh/SKILL-MAP.md) |
| Release history and version naming | [CHANGELOG_EN.md](CHANGELOG_EN.md) |
| 273 field cases and 40 rules | [knowledge-builtin/portable/README.md](knowledge-builtin/portable/README.md) |
| Artifact templates | [templates/README.md](templates/README.md) |

## Maintenance and versioning

- The **single source of truth** for skills is `dsh/skills/`; installed artifacts are regenerable. Re-run `install.ps1` after edits; never hand-edit `~/.dsh`.
- Every change must pass all eight self-check sections; gates are fail-closed (unable to run counts as failure).
- Versioning: release `X.Y.Z`, where `X` is the framework generation (currently 3) and `Z` is a FIX; the protocol version is separate (currently v2, `spec/engineering-framework-v2.md`; v1 is frozen). Full rules and history: [CHANGELOG_EN.md](CHANGELOG_EN.md).
- **Design purpose**: the framework is built by minimal necessity — preset rows, gates, skills and docs keep only what has a reason to exist (host-preset parity is not a reason). That is a property of the framework's own design, not a working goal for users: a session still delivers in full against the spec and the given goal.

## License

MITNC-1.0 (MIT + NO CLAUDE, SPDX: LicenseRef-MITNC-1.0) with Addendum A. See [LICENSE](LICENSE).

## Archive

The Reasonix host format (dot-named skills, `.reasonix/skills/`, `install.py`/`validate_manifest.py`) stopped being maintained on 2026-08-21 and is archived under `archive/reasonix/` (RESTORE.md included). The framework core (`spec/`, `templates/`, `knowledge-builtin/`, `scripts/merge_index.py`) remains.
