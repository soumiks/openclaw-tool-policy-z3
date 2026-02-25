; ============================================================================
; subagent.smt2 — Subagent Deny Lists and alsoAllow Override
; ============================================================================
; Models resolveSubagentToolPolicy from pi-tools.policy.ts.
;
; Subagents have two tiers of denied tools:
;   1. SUBAGENT_TOOL_DENY_ALWAYS — always denied regardless of depth
;   2. SUBAGENT_TOOL_DENY_LEAF — additional denies at leaf depth
;
; Leaf detection: depth >= max(1, floor(maxSpawnDepth))
;
; The alsoAllow mechanism lets config override specific denies:
;   effective_deny = base_deny.filter(t => !explicitAllow.has(t))
;   where explicitAllow = union(allow, alsoAllow)
;
; Faithful to: pi-tools.policy.ts (resolveSubagentDenyList, resolveSubagentToolPolicy)
; ============================================================================

; Requires tools.smt2 to be loaded first.

; --------------------------------------------------------------------------
; 1. SUBAGENT_TOOL_DENY_ALWAYS
; --------------------------------------------------------------------------
; Always denied for subagents:
;   gateway, agents_list, whatsapp_login, session_status, cron,
;   memory_search, memory_get, sessions_send

(define-fun subagent_deny_always ((t Tool)) Bool
  (or (= t gateway_)
      (= t agents_list_)
      (= t whatsapp_login_)
      (= t session_status_)
      (= t cron_)
      (= t memory_search_)
      (= t memory_get_)
      (= t sessions_send_)))

; --------------------------------------------------------------------------
; 2. SUBAGENT_TOOL_DENY_LEAF (additional)
; --------------------------------------------------------------------------
; Additional denies at leaf depth:
;   sessions_list, sessions_history, sessions_spawn

(define-fun subagent_deny_leaf_extra ((t Tool)) Bool
  (or (= t sessions_list_)
      (= t sessions_history_)
      (= t sessions_spawn_)))

; Combined leaf deny (always + leaf extras)
(define-fun subagent_deny_leaf ((t Tool)) Bool
  (or (subagent_deny_always t)
      (subagent_deny_leaf_extra t)))

; --------------------------------------------------------------------------
; 3. Depth and Leaf Calculation
; --------------------------------------------------------------------------

(declare-const depth Int)
(declare-const max_spawn_depth Int)

; is_leaf = depth >= max(1, floor(maxSpawnDepth))
; Since maxSpawnDepth is typically a positive integer, max(1, floor(x)) = max(1, x)
(declare-const effective_max_depth Int)
(assert (= effective_max_depth (ite (>= max_spawn_depth 1) max_spawn_depth 1)))

(declare-const is_leaf Bool)
(assert (= is_leaf (>= depth effective_max_depth)))

; Base deny set selection based on depth
(define-fun subagent_base_deny ((t Tool)) Bool
  (ite is_leaf
    (subagent_deny_leaf t)
    (subagent_deny_always t)))

; --------------------------------------------------------------------------
; 4. alsoAllow Override Mechanism
; --------------------------------------------------------------------------
; The config can specify tools.subagents.tools.allow and .alsoAllow.
; explicitAllow = union(allow, alsoAllow)
; Items in explicitAllow are removed from the base deny list.

(declare-fun also_allow (Tool) Bool)    ; from config alsoAllow
(declare-fun explicit_allow (Tool) Bool) ; union of allow + alsoAllow

; --------------------------------------------------------------------------
; 5. Effective Subagent Deny
; --------------------------------------------------------------------------
; A tool is denied iff it's in the base deny AND NOT in explicit_allow.

(define-fun subagent_effective_deny ((t Tool)) Bool
  (and (subagent_base_deny t)
       (not (explicit_allow t))))

; A tool passes the subagent gate iff it's NOT effectively denied
(define-fun passes_subagent_gate ((t Tool)) Bool
  (not (subagent_effective_deny t)))

; --------------------------------------------------------------------------
; 6. Full Subagent Policy (deny + optional allow filtering)
; --------------------------------------------------------------------------
; The resolved policy also has an allow list (merged allow + alsoAllow).
; If allow is specified, tools must be in it (standard allow semantics).
; The deny list is the effective deny computed above.
;
; For the full model, compose with pipeline.smt2:
;   subagent_accessible(t) = pipeline_allows(t) ∧ passes_subagent_gate(t)

; --------------------------------------------------------------------------
; Smoke test: gateway is always denied (no alsoAllow)
; --------------------------------------------------------------------------
(push 1)
(assert (= depth 1))
(assert (= max_spawn_depth 2))
(assert (not (explicit_allow gateway_)))
(assert (passes_subagent_gate gateway_))
(check-sat) ; Expected: unsat (gateway in deny_always, not overridden)
(pop 1)

; Smoke test: sessions_spawn allowed for orchestrator (depth < maxSpawnDepth)
(push 1)
(assert (= depth 1))
(assert (= max_spawn_depth 2))
(assert (not (explicit_allow sessions_spawn_)))
(assert (not (passes_subagent_gate sessions_spawn_)))
(check-sat) ; Expected: unsat (sessions_spawn NOT in deny_always, so it passes)
(pop 1)

; Smoke test: sessions_spawn denied at leaf depth
(push 1)
(assert (= depth 2))
(assert (= max_spawn_depth 2))
(assert (not (explicit_allow sessions_spawn_)))
(assert (passes_subagent_gate sessions_spawn_))
(check-sat) ; Expected: unsat (sessions_spawn in deny_leaf, depth=max)
(pop 1)

; Smoke test: alsoAllow can override a deny
(push 1)
(assert (= depth 1))
(assert (= max_spawn_depth 2))
(assert (explicit_allow memory_search_))
(assert (not (passes_subagent_gate memory_search_)))
(check-sat) ; Expected: unsat (memory_search denied but overridden by explicit_allow)
(pop 1)

(echo "subagent.smt2 loaded successfully")
