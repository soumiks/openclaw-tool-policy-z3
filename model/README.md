# Z3 Model — OpenClaw Tool Policy Pipeline

## Files

| File | Description | Standalone? |
|---|---|---|
| `tools.smt2` | Tool universe (26 constructors), aliases, groups, globs | ✅ Yes |
| `pipeline.smt2` | 7-step filtering semantics with symbolic allow/deny | ❌ Needs `tools.smt2` |
| `profiles.smt2` | minimal/coding/messaging/full profile presets | ❌ Needs `tools.smt2` |
| `owner-only.smt2` | Post-pipeline owner-only gate | ❌ Needs `tools.smt2` |
| `subagent.smt2` | Subagent deny lists + alsoAllow overrides | ❌ Needs `tools.smt2` |
| `all.smt2` | Combined loader (includes all in order) | ✅ Yes |

## Usage

```bash
# Run everything (all smoke tests)
z3 all.smt2

# Run individual file (prepend tools.smt2)
cat tools.smt2 pipeline.smt2 | z3 -in

# Run tools.smt2 standalone
z3 tools.smt2
```

All smoke tests should output `unsat` (meaning the negated test properties are unsatisfiable = the properties hold).

## Source Correspondence

| SMT File | OpenClaw Source |
|---|---|
| `tools.smt2` | `src/agents/tool-catalog.ts`, `src/agents/tool-policy-shared.ts` |
| `pipeline.smt2` | `src/agents/tool-policy-pipeline.ts`, `src/agents/pi-tools.policy.ts` |
| `profiles.smt2` | `src/agents/tool-catalog.ts` (CORE_TOOL_PROFILES) |
| `owner-only.smt2` | `src/agents/tool-policy.ts` (applyOwnerOnlyToolPolicy) |
| `subagent.smt2` | `src/agents/pi-tools.policy.ts` (resolveSubagentToolPolicy) |

## Architecture

The model uses a finite enumerated `Tool` datatype (26 values). This makes all properties decidable and fast (milliseconds).

Pipeline steps use **uninterpreted functions** `step_i_allow/deny : Tool → Bool` — these are symbolic, representing any possible config. Security properties universally quantify over all configs by leaving these functions unconstrained and checking satisfiability of negated invariants.

For **concrete config verification** (Phase 3), the translator will constrain these functions to match the actual allow/deny lists from a real `openclaw.yaml`.
