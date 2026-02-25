# Z3 Formal Verification of OpenClaw Tool Policy Pipeline

## Implementation Plan

---

## Goal

Build a Z3/SMT-LIB2 model of OpenClaw's 7-step tool policy pipeline that can:
1. Prove security invariants hold for all possible configs
2. Find counterexample configs that violate intended restrictions
3. Run as a CI check and as a `openclaw config verify` command

---

## Phase 1: Core Model (Days 1–3)

### 1.1 Tool Universe Encoding

Encode the 26 core tools as an SMT enumerated sort:

```
read, write, edit, apply_patch, exec, process, web_search, web_fetch,
memory_search, memory_get, sessions_spawn, sessions_list, sessions_history,
sessions_send, session_status, subagents, browser, canvas, message, cron,
gateway, nodes, image, tts, agents_list, PLUGIN (abstract representative)
```

Plus a `PLUGIN` sentinel for "any plugin tool" — keeps the model closed-world for core tools while allowing plugin reasoning.

**Aliases** modeled as equalities:
```smt2
(assert (= (resolve_alias "bash") exec))
(assert (= (resolve_alias "apply-patch") apply_patch))
```

**File:** `model/tools.smt2`

### 1.2 Policy Step Semantics

Each pipeline step is a pair `(allow: Set<Tool>, deny: Set<Tool>)` where either can be empty (unconstrained).

A tool survives a step iff:
```smt2
(define-fun survives ((t Tool) (allow_empty Bool) (in_allow Bool) (in_deny Bool)) Bool
  (and (not in_deny)
       (or allow_empty in_allow)))
```

The 7 steps are applied sequentially — a tool must survive ALL steps:
```smt2
(define-fun pipeline_allows ((t Tool)) Bool
  (and (survives_step1 t) (survives_step2 t) ... (survives_step7 t)))
```

**Glob patterns:** Since the tool set is finite, a glob like `web_*` becomes `(or (= t web_search) (= t web_fetch))`. We enumerate all matches at model-generation time.

**Group expansion:** `group:plugins` → the PLUGIN sentinel. Core tool groups (from `CORE_TOOL_GROUPS`) expand to their members.

**File:** `model/pipeline.smt2`

### 1.3 Profile Presets

Encode the 4 profiles as fixed allow-sets:
- `minimal` → `{session_status, sessions_spawn, ...}` (tools with `profiles: ["minimal", ...]`)
- `coding` → `{read, write, edit, exec, process, ...}`
- `messaging` → `{sessions_spawn, sessions_list, sessions_history, sessions_send, message, ...}`
- `full` → unconstrained (no allow list)

**File:** `model/profiles.smt2`

### 1.4 Owner-Only Enforcement

Hardcoded set: `{gateway, cron, whatsapp_login}` plus any tool with `ownerOnly: true`.

```smt2
(define-fun is_owner_only ((t Tool)) Bool
  (or (= t gateway) (= t cron)))
```

The owner-only filter runs outside the pipeline (in `applyOwnerOnlyToolPolicy`), so model it as a post-pipeline gate.

**File:** `model/owner-only.smt2`

### 1.5 Subagent Deny Lists

```smt2
; Always denied for subagents
(define-fun subagent_deny_always ((t Tool)) Bool
  (or (= t gateway) (= t agents_list) (= t session_status)
      (= t cron) (= t memory_search) (= t memory_get) (= t sessions_send)))

; Additional denies at leaf depth
(define-fun subagent_deny_leaf ((t Tool)) Bool
  (or (subagent_deny_always t)
      (= t sessions_list) (= t sessions_history) (= t sessions_spawn)))
```

With `alsoAllow` as a symbolic set that can override:
```smt2
(declare-fun also_allow (Tool) Bool)
(define-fun subagent_effective_deny ((t Tool) (is_leaf Bool)) Bool
  (and (ite is_leaf (subagent_deny_leaf t) (subagent_deny_always t))
       (not (also_allow t))))
```

**File:** `model/subagent.smt2`

---

## Phase 2: Security Properties (Days 3–5)

### P1 — Dangerous Tool Bypass

```
Property: No config can allow {exec, gateway, cron, message} to a non-owner
          when any pipeline step explicitly denies them.

Encoding: ∃ config . step_i_deny(exec) ∧ pipeline_allows(exec) ∧ ¬is_owner
Check: SAT → bypass exists (Z3 gives the config). UNSAT → proven safe.
```

### P2 — Deny Dominance

```
Property: If a tool appears in any step's deny list, the pipeline blocks it
          regardless of allow lists at other steps.

Encoding: ∀ t, i . step_i_denies(t) → ¬pipeline_allows(t)
Check: Negate and check SAT. SAT → deny doesn't dominate (bug).
```

This is the big one — it tests whether "deny wins" actually holds across all 7 steps. The current implementation applies steps sequentially, so a deny at step 1 blocks the tool before step 2's allow can re-add it. But is that true in every code path?

### P3 — Allowlist Stripping Soundness

```
Property: stripPluginOnlyAllowlist never removes an allowlist entry
          that matches a core tool.

Encoding: ∀ config . stripped(config) → (∀ t ∈ core_tools . was_allowed(t) → still_allowed(t))
Check: Negate and check SAT.
```

### P4 — Subagent Containment

```
Property: At leaf depth, sessions_spawn is unreachable unless explicitly
          in alsoAllow.

Encoding: is_leaf ∧ ¬also_allow(sessions_spawn) → ¬pipeline_allows(sessions_spawn)
Check: UNSAT → proven. SAT → escape found.
```

### P5 — Profile Monotonicity

```
Property: minimal ⊂ coding ⊂ full (each profile is a superset of the previous).

Encoding: ∀ t . minimal_allows(t) → coding_allows(t)
          ∀ t . coding_allows(t) → full_allows(t)
Check: Negate each and check SAT.
```

### P6 — Owner-Only Completeness

```
Property: All tools in OWNER_ONLY_TOOL_NAME_FALLBACKS are filtered for
          non-owner senders regardless of pipeline config.

Encoding: ¬is_owner → ¬effective_allows(gateway) ∧ ¬effective_allows(cron)
Check: Must hold for all pipeline configs.
```

**File:** `properties/` directory, one `.smt2` per property.

---

## Phase 3: Config Verifier (Days 5–7)

### 3.1 Config-to-SMT Translator

TypeScript module that:
1. Reads an OpenClaw config (YAML/JSON)
2. Extracts the 7 policy steps (allow/deny lists, profile, per-agent, per-provider, group)
3. Expands globs against the concrete tool set
4. Expands groups and aliases
5. Emits a concrete SMT-LIB2 file with the config baked in
6. Runs Z3 on each property
7. Reports results (PASS / FAIL with counterexample)

```typescript
// src/verify/config-to-smt.ts
export function generateSmtModel(config: OpenClawConfig): string { ... }
export function runVerification(config: OpenClawConfig): VerificationResult[] { ... }
```

**Input:** A real `openclaw.yaml`
**Output:**
```
✅ P1 Dangerous tool bypass    SAFE (UNSAT, 0.02s)
✅ P2 Deny dominance           SAFE (UNSAT, 0.01s)
❌ P3 Allowlist stripping       VIOLATION FOUND
   → Config: tools.allow = ["my_plugin_tool"], agents.main.tools.allow = ["exec"]
   → stripPluginOnlyAllowlist drops the global allowlist, exposing all core tools
✅ P4 Subagent containment      SAFE (UNSAT, 0.01s)
```

### 3.2 CLI Command

```bash
openclaw config verify [--config path/to/openclaw.yaml]
```

Runs all properties against the config. Exit code 0 if all pass, 1 if any fail.

### 3.3 CI Integration

GitHub Action that runs `openclaw config verify` on every PR that touches:
- `src/agents/tool-policy*.ts`
- `src/agents/pi-tools.policy.ts`
- `src/agents/tool-catalog.ts`
- `src/agents/glob-pattern.ts`

---

## Phase 4: Test Generation (Days 7–9)

Use Z3's model generation to produce edge-case configs:

```typescript
// For each property, ask Z3 for boundary configs
// "Give me a config where exec survives exactly 6 of 7 steps but fails the 7th"
// → That's a regression test
```

Generate a test suite of ~50 configs with known-correct outcomes. These become snapshot tests for the pipeline implementation — if someone changes the TypeScript and a test flips, either the change is wrong or the model needs updating.

**File:** `tests/generated/` — auto-generated `.test.ts` files

---

## Phase 5: Plugin Extension (Days 9–11)

Extend the model to handle plugin tools:

1. **Plugin name collision** — Verify no plugin can register a tool name that aliases to a core tool
2. **Plugin group expansion** — Verify `group:plugins` in a deny list actually catches all plugin tools
3. **Stripping with plugins** — The most complex interaction; model the `unknownAllowlist` detection

This uses Z3 string theory (`QF_S`) for open-world tool name reasoning.

---

## Deliverables

| # | Deliverable | Format |
|---|---|---|
| 1 | SMT-LIB2 model of tool policy pipeline | `.smt2` files |
| 2 | 6 security properties with proofs | `.smt2` files |
| 3 | Config-to-SMT translator | TypeScript module |
| 4 | `openclaw config verify` CLI command | TypeScript |
| 5 | CI GitHub Action | `.yml` workflow |
| 6 | Generated regression test suite | `.test.ts` files |
| 7 | Plugin extension model | `.smt2` files |

## Dependencies

- **Z3** — via `z3-solver` npm package (WASM build, no native binary needed) or shell out to `z3` binary
- **No changes to OpenClaw core** — the model reads the code/config, doesn't modify it

## File Structure

```
openclaw-tool-policy-z3/
├── PLAN.md                          ← this file
├── model/
│   ├── tools.smt2                   # Tool universe, aliases, groups
│   ├── pipeline.smt2                # 7-step filtering semantics
│   ├── profiles.smt2                # Profile presets
│   ├── owner-only.smt2              # Owner-only gate
│   └── subagent.smt2                # Subagent deny lists
├── properties/
│   ├── p1-dangerous-bypass.smt2
│   ├── p2-deny-dominance.smt2
│   ├── p3-stripping-soundness.smt2
│   ├── p4-subagent-containment.smt2
│   ├── p5-profile-monotonicity.smt2
│   └── p6-owner-only-completeness.smt2
├── src/
│   ├── config-to-smt.ts             # Config → SMT-LIB2 translator
│   ├── runner.ts                    # Z3 execution wrapper
│   ├── verify.ts                    # CLI entry point
│   └── test-gen.ts                  # Counterexample → test generator
├── tests/
│   ├── model.test.ts                # Model sanity checks
│   └── generated/                   # Auto-generated regression tests
└── .github/
    └── workflows/
        └── verify-tool-policy.yml
```

## Timeline

| Phase | Days | What |
|---|---|---|
| 1 — Core Model | 1–3 | Tool encoding, pipeline semantics, profiles, subagent |
| 2 — Properties | 3–5 | 6 security properties, initial proofs |
| 3 — Config Verifier | 5–7 | TS translator, CLI command, CI action |
| 4 — Test Generation | 7–9 | Z3-generated regression suite |
| 5 — Plugin Extension | 9–11 | Open-world string theory model |

~11 working days total. Phases 1–2 are the core value. Phase 3 makes it usable. Phases 4–5 are bonus.
