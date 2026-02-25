; ============================================================================
; pipeline.smt2 — 7-Step Tool Policy Pipeline Semantics
; ============================================================================
; Models the sequential filtering pipeline from tool-policy-pipeline.ts.
; Each step has an allow set and deny set (as uninterpreted functions).
; A tool survives a step iff: NOT denied AND (allow is empty OR in allow).
; Pipeline result = survives ALL 7 steps.
;
; The 7 steps (from buildDefaultToolPolicyPipelineSteps):
;   1. tools.profile           — profile-based allow/deny
;   2. tools.byProvider.profile — provider-specific profile
;   3. tools.allow             — global allow/deny
;   4. tools.byProvider.allow  — global provider allow/deny
;   5. agents.<id>.tools.allow — per-agent allow/deny
;   6. agents.<id>.tools.byProvider.allow — per-agent provider
;   7. group tools.allow       — channel/group-based
;
; Faithful to: tool-policy-pipeline.ts, pi-tools.policy.ts (filterToolsByPolicy)
; ============================================================================

; Requires tools.smt2 to be loaded first (or include the Tool datatype).
; For standalone use, uncomment:
; (include "tools.smt2")

; --------------------------------------------------------------------------
; 1. Step Allow/Deny as Symbolic Functions
; --------------------------------------------------------------------------
; Each step i has:
;   step_i_allow(t) — true if tool t is in the allow set
;   step_i_deny(t)  — true if tool t is in the deny set
;   step_i_active   — true if this step has a policy (not skipped)
;   step_i_allow_empty — true if allow list is empty/undefined

; Step 1: Profile policy
(declare-fun step1_allow (Tool) Bool)
(declare-fun step1_deny (Tool) Bool)
(declare-const step1_active Bool)
(declare-const step1_allow_empty Bool)

; Step 2: Provider profile policy
(declare-fun step2_allow (Tool) Bool)
(declare-fun step2_deny (Tool) Bool)
(declare-const step2_active Bool)
(declare-const step2_allow_empty Bool)

; Step 3: Global tools policy
(declare-fun step3_allow (Tool) Bool)
(declare-fun step3_deny (Tool) Bool)
(declare-const step3_active Bool)
(declare-const step3_allow_empty Bool)

; Step 4: Global provider policy
(declare-fun step4_allow (Tool) Bool)
(declare-fun step4_deny (Tool) Bool)
(declare-const step4_active Bool)
(declare-const step4_allow_empty Bool)

; Step 5: Per-agent policy
(declare-fun step5_allow (Tool) Bool)
(declare-fun step5_deny (Tool) Bool)
(declare-const step5_active Bool)
(declare-const step5_allow_empty Bool)

; Step 6: Per-agent provider policy
(declare-fun step6_allow (Tool) Bool)
(declare-fun step6_deny (Tool) Bool)
(declare-const step6_active Bool)
(declare-const step6_allow_empty Bool)

; Step 7: Group policy
(declare-fun step7_allow (Tool) Bool)
(declare-fun step7_deny (Tool) Bool)
(declare-const step7_active Bool)
(declare-const step7_allow_empty Bool)

; --------------------------------------------------------------------------
; 2. Survival Semantics
; --------------------------------------------------------------------------
; From filterToolsByPolicy / makeToolPolicyMatcher in pi-tools.policy.ts:
;   1. If tool matches any deny pattern → blocked
;   2. If allow is empty → allowed
;   3. If tool matches any allow pattern → allowed
;   4. Special: apply_patch passes if exec is in allow
;   5. Otherwise → blocked
;
; We model the core logic (steps 1-3) plus the apply_patch special case.

(define-fun survives_step ((t Tool) (active Bool) (allow_empty Bool)
                           (in_allow Bool) (in_deny Bool)) Bool
  (ite (not active)
    true  ; inactive step → tool passes through
    (and (not in_deny)
         (or allow_empty in_allow))))

; apply_patch special case: if exec is in allow, apply_patch also passes
(define-fun survives_step_with_patch
  ((t Tool) (active Bool) (allow_empty Bool)
   (in_allow Bool) (in_deny Bool) (exec_in_allow Bool)) Bool
  (ite (not active)
    true
    (and (not in_deny)
         (or allow_empty
             in_allow
             (and (= t apply_patch_) exec_in_allow)))))

; --------------------------------------------------------------------------
; 3. Per-Step Survival
; --------------------------------------------------------------------------

(define-fun survives_step1 ((t Tool)) Bool
  (survives_step_with_patch t step1_active step1_allow_empty
    (step1_allow t) (step1_deny t) (step1_allow exec_)))

(define-fun survives_step2 ((t Tool)) Bool
  (survives_step_with_patch t step2_active step2_allow_empty
    (step2_allow t) (step2_deny t) (step2_allow exec_)))

(define-fun survives_step3 ((t Tool)) Bool
  (survives_step_with_patch t step3_active step3_allow_empty
    (step3_allow t) (step3_deny t) (step3_allow exec_)))

(define-fun survives_step4 ((t Tool)) Bool
  (survives_step_with_patch t step4_active step4_allow_empty
    (step4_allow t) (step4_deny t) (step4_allow exec_)))

(define-fun survives_step5 ((t Tool)) Bool
  (survives_step_with_patch t step5_active step5_allow_empty
    (step5_allow t) (step5_deny t) (step5_allow exec_)))

(define-fun survives_step6 ((t Tool)) Bool
  (survives_step_with_patch t step6_active step6_allow_empty
    (step6_allow t) (step6_deny t) (step6_allow exec_)))

(define-fun survives_step7 ((t Tool)) Bool
  (survives_step_with_patch t step7_active step7_allow_empty
    (step7_allow t) (step7_deny t) (step7_allow exec_)))

; --------------------------------------------------------------------------
; 4. Pipeline Result: survives ALL 7 steps
; --------------------------------------------------------------------------

(define-fun pipeline_allows ((t Tool)) Bool
  (and (survives_step1 t)
       (survives_step2 t)
       (survives_step3 t)
       (survives_step4 t)
       (survives_step5 t)
       (survives_step6 t)
       (survives_step7 t)))

; --------------------------------------------------------------------------
; 5. stripPluginOnlyAllowlist Semantics
; --------------------------------------------------------------------------
; When an allowlist contains ONLY plugin/unknown entries (no core tool entries),
; the allowlist is stripped (set to undefined/empty) so core tools aren't
; accidentally blocked. This is modeled as a constraint on step_i_allow_empty:
; if the configured allow only has plugin tools → step_i_allow_empty = true.
;
; This is a pre-processing step in the pipeline. For concrete configs,
; the config-to-SMT translator will set allow_empty accordingly.
; Here we just note the semantic: it only affects the allow set, not deny.

; --------------------------------------------------------------------------
; 6. Glob Expansion
; --------------------------------------------------------------------------
; Since Tool is a finite enumerated sort, glob patterns expand to
; disjunctions at model-generation time. For example:
;   "web_*" in deny → (step_i_deny web_search_) ∧ (step_i_deny web_fetch_)
;   "*" in allow → step_i_allow_empty is effectively true (matches all)
;
; The compileGlobPattern function handles three cases:
;   - "*" → matches all (kind: "all")
;   - no wildcards → exact match (kind: "exact")
;   - contains "*" → regex (kind: "regex")
;
; For concrete configs, globs are expanded against the 26-element tool set
; before encoding. In the symbolic model, we keep allow/deny as uninterpreted
; functions that the properties will constrain.

; --------------------------------------------------------------------------
; 7. Group Expansion
; --------------------------------------------------------------------------
; expandToolGroups replaces group:X entries with their member tools.
; This happens before glob compilation. For example:
;   ["group:fs", "exec"] → ["read", "write", "edit", "apply_patch", "exec"]
;
; In concrete configs, group expansion is done by the translator.
; In the symbolic model, groups are modeled in tools.smt2.

; --------------------------------------------------------------------------
; Smoke test: If all steps are inactive, every tool passes
; --------------------------------------------------------------------------
(push 1)
(assert (not step1_active))
(assert (not step2_active))
(assert (not step3_active))
(assert (not step4_active))
(assert (not step5_active))
(assert (not step6_active))
(assert (not step7_active))
; Now pipeline_allows should be true for any tool
(assert (not (pipeline_allows exec_)))
(check-sat) ; Expected: unsat (all inactive → everything passes)
(pop 1)

; Smoke test 2: A deny at any active step blocks the tool
(push 1)
(assert step3_active)
(assert (step3_deny exec_))
(assert (pipeline_allows exec_))
(check-sat) ; Expected: unsat (denied at step 3 → can't pass)
(pop 1)

(echo "pipeline.smt2 loaded successfully")
