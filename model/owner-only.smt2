; ============================================================================
; owner-only.smt2 — Owner-Only Post-Pipeline Gate
; ============================================================================
; Models applyOwnerOnlyToolPolicy from tool-policy.ts.
; This gate runs AFTER the 7-step pipeline and filters tools that are
; restricted to the owner sender.
;
; Owner-only tools are determined by:
;   1. OWNER_ONLY_TOOL_NAME_FALLBACKS: {"whatsapp_login", "cron", "gateway"}
;   2. tool.ownerOnly === true property (runtime, not modeled statically
;      for core tools since none have it set by default — extensible via PLUGIN)
;
; Behavior:
;   - If sender IS owner: all tools pass (but execution is wrapped with guard)
;   - If sender is NOT owner: owner-only tools are filtered OUT entirely
;
; Faithful to: tool-policy.ts (applyOwnerOnlyToolPolicy, isOwnerOnlyTool,
;              OWNER_ONLY_TOOL_NAME_FALLBACKS)
; ============================================================================

; Requires tools.smt2 to be loaded first.

; --------------------------------------------------------------------------
; 1. Owner-Only Tool Set
; --------------------------------------------------------------------------
; Hardcoded in OWNER_ONLY_TOOL_NAME_FALLBACKS:
;   whatsapp_login, cron, gateway

(define-fun is_owner_only_by_name ((t Tool)) Bool
  (or (= t gateway_) (= t cron_) (= t whatsapp_login_)))

; The ownerOnly property on the tool object. For core tools this is not set
; by default. Modeled as a symbolic function for extensibility (plugins
; can set ownerOnly: true).
(declare-fun has_owner_only_property (Tool) Bool)

; Combined: a tool is owner-only if either condition holds
(define-fun is_owner_only ((t Tool)) Bool
  (or (is_owner_only_by_name t)
      (has_owner_only_property t)))

; --------------------------------------------------------------------------
; 2. Sender Context
; --------------------------------------------------------------------------

(declare-const sender_is_owner Bool)

; --------------------------------------------------------------------------
; 3. Owner-Only Gate
; --------------------------------------------------------------------------
; Post-pipeline filter: if not owner, remove owner-only tools.
; If owner, all tools pass (they get execution guards but aren't removed).

(define-fun passes_owner_gate ((t Tool)) Bool
  (or sender_is_owner
      (not (is_owner_only t))))

; --------------------------------------------------------------------------
; 4. Effective Access (pipeline + owner gate)
; --------------------------------------------------------------------------
; This combines with pipeline_allows from pipeline.smt2.
; A tool is effectively accessible iff it passes the pipeline AND the
; owner-only gate.
;
; (define-fun effective_allows ((t Tool)) Bool
;   (and (pipeline_allows t) (passes_owner_gate t)))
;
; Uncomment when composing with pipeline.smt2.

; --------------------------------------------------------------------------
; 5. Default Core Tool Owner-Only Properties
; --------------------------------------------------------------------------
; No core tools have ownerOnly: true by default in the code.
; Only the name-based fallbacks apply.

(assert (not (has_owner_only_property read_)))
(assert (not (has_owner_only_property write_)))
(assert (not (has_owner_only_property edit_)))
(assert (not (has_owner_only_property apply_patch_)))
(assert (not (has_owner_only_property exec_)))
(assert (not (has_owner_only_property process_)))
(assert (not (has_owner_only_property web_search_)))
(assert (not (has_owner_only_property web_fetch_)))
(assert (not (has_owner_only_property memory_search_)))
(assert (not (has_owner_only_property memory_get_)))
(assert (not (has_owner_only_property sessions_list_)))
(assert (not (has_owner_only_property sessions_history_)))
(assert (not (has_owner_only_property sessions_send_)))
(assert (not (has_owner_only_property sessions_spawn_)))
(assert (not (has_owner_only_property subagents_)))
(assert (not (has_owner_only_property session_status_)))
(assert (not (has_owner_only_property browser_)))
(assert (not (has_owner_only_property canvas_)))
(assert (not (has_owner_only_property message_)))
(assert (not (has_owner_only_property cron_)))
(assert (not (has_owner_only_property gateway_)))
(assert (not (has_owner_only_property nodes_)))
(assert (not (has_owner_only_property agents_list_)))
(assert (not (has_owner_only_property image_)))
(assert (not (has_owner_only_property tts_)))
(assert (not (has_owner_only_property whatsapp_login_)))

; --------------------------------------------------------------------------
; Smoke test: Non-owner cannot access gateway
; --------------------------------------------------------------------------
(push 1)
(assert (not sender_is_owner))
(assert (passes_owner_gate gateway_))
(check-sat) ; Expected: unsat (gateway is owner-only, non-owner blocked)
(pop 1)

; Smoke test: Owner CAN access gateway
(push 1)
(assert sender_is_owner)
(assert (not (passes_owner_gate gateway_)))
(check-sat) ; Expected: unsat (owner passes everything)
(pop 1)

; Smoke test: Non-owner CAN access exec (not owner-only)
(push 1)
(assert (not sender_is_owner))
(assert (not (passes_owner_gate exec_)))
(check-sat) ; Expected: unsat (exec is not owner-only)
(pop 1)

(echo "owner-only.smt2 loaded successfully")
