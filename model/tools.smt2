; ============================================================================
; tools.smt2 — Tool Universe, Aliases, and Group Definitions
; ============================================================================
; Encodes the 25 core tools + PLUGIN sentinel as an enumerated SMT datatype.
; Faithful to: tool-catalog.ts, tool-policy-shared.ts
; ============================================================================

; --------------------------------------------------------------------------
; 1. Tool Enumerated Sort
; --------------------------------------------------------------------------
; 25 core tools from CORE_TOOL_DEFINITIONS + PLUGIN sentinel.
; Note: whatsapp_login is referenced in owner-only but is not a core tool
; in the catalog — we include it as a special case.

(declare-datatypes ((Tool 0)) ((
  (read_) (write_) (edit_) (apply_patch_) (exec_) (process_)
  (web_search_) (web_fetch_)
  (memory_search_) (memory_get_)
  (sessions_list_) (sessions_history_) (sessions_send_) (sessions_spawn_)
  (subagents_) (session_status_)
  (browser_) (canvas_)
  (message_)
  (cron_) (gateway_)
  (nodes_)
  (agents_list_)
  (image_) (tts_)
  (whatsapp_login_)
  (PLUGIN)
)))

; --------------------------------------------------------------------------
; 2. Tool Name Aliases
; --------------------------------------------------------------------------
; From TOOL_NAME_ALIASES in tool-policy-shared.ts:
;   bash → exec
;   apply-patch → apply_patch
;
; Since our sort is closed-world with finite constructors, aliases are
; simply documented here. In concrete config translation, the alias
; resolution happens before encoding (normalizeToolName maps "bash" to
; exec_ and "apply-patch" to apply_patch_ during SMT generation).
;
; For symbolic reasoning, all references use the canonical constructor names.

; --------------------------------------------------------------------------
; 3. Core Tool Predicate (excludes PLUGIN)
; --------------------------------------------------------------------------

(define-fun is_core_tool ((t Tool)) Bool
  (not (= t PLUGIN)))

; --------------------------------------------------------------------------
; 4. Section Groups (from CORE_TOOL_SECTION_ORDER + definitions)
; --------------------------------------------------------------------------
; group:fs
(define-fun in_group_fs ((t Tool)) Bool
  (or (= t read_) (= t write_) (= t edit_) (= t apply_patch_)))

; group:runtime
(define-fun in_group_runtime ((t Tool)) Bool
  (or (= t exec_) (= t process_)))

; group:web
(define-fun in_group_web ((t Tool)) Bool
  (or (= t web_search_) (= t web_fetch_)))

; group:memory
(define-fun in_group_memory ((t Tool)) Bool
  (or (= t memory_search_) (= t memory_get_)))

; group:sessions
(define-fun in_group_sessions ((t Tool)) Bool
  (or (= t sessions_list_) (= t sessions_history_) (= t sessions_send_)
      (= t sessions_spawn_) (= t subagents_) (= t session_status_)))

; group:ui
(define-fun in_group_ui ((t Tool)) Bool
  (or (= t browser_) (= t canvas_)))

; group:messaging
(define-fun in_group_messaging ((t Tool)) Bool
  (= t message_))

; group:automation
(define-fun in_group_automation ((t Tool)) Bool
  (or (= t cron_) (= t gateway_)))

; group:nodes
(define-fun in_group_nodes ((t Tool)) Bool
  (= t nodes_))

; group:agents
(define-fun in_group_agents ((t Tool)) Bool
  (= t agents_list_))

; group:media
(define-fun in_group_media ((t Tool)) Bool
  (or (= t image_) (= t tts_)))

; --------------------------------------------------------------------------
; 5. group:openclaw (tools with includeInOpenClawGroup: true)
; --------------------------------------------------------------------------
; From tool-catalog.ts: all tools EXCEPT read, write, edit, apply_patch,
; exec, process (which don't have includeInOpenClawGroup).

(define-fun in_group_openclaw ((t Tool)) Bool
  (or (= t web_search_) (= t web_fetch_)
      (= t memory_search_) (= t memory_get_)
      (= t sessions_list_) (= t sessions_history_) (= t sessions_send_)
      (= t sessions_spawn_) (= t subagents_) (= t session_status_)
      (= t browser_) (= t canvas_)
      (= t message_)
      (= t cron_) (= t gateway_)
      (= t nodes_)
      (= t agents_list_)
      (= t image_) (= t tts_)))

; --------------------------------------------------------------------------
; 6. group:plugins — matches the PLUGIN sentinel
; --------------------------------------------------------------------------

(define-fun in_group_plugins ((t Tool)) Bool
  (= t PLUGIN))

; --------------------------------------------------------------------------
; 7. Glob Pattern Helpers
; --------------------------------------------------------------------------
; Since the tool set is finite, globs expand to disjunctions.
; Example: web_* matches web_search_ and web_fetch_
; These are provided as helper predicates for common patterns.

(define-fun matches_web_star ((t Tool)) Bool
  (or (= t web_search_) (= t web_fetch_)))

(define-fun matches_memory_star ((t Tool)) Bool
  (or (= t memory_search_) (= t memory_get_)))

(define-fun matches_sessions_star ((t Tool)) Bool
  (or (= t sessions_list_) (= t sessions_history_) (= t sessions_send_)
      (= t sessions_spawn_) (= t session_status_)))

; Note: subagents_ does NOT match sessions_* (different prefix)

; wildcard * matches everything
(define-fun matches_star ((t Tool)) Bool true)

; --------------------------------------------------------------------------
; Smoke test: exec_ is a core tool and is in group:runtime
; --------------------------------------------------------------------------
(push 1)
(assert (not (and (is_core_tool exec_) (in_group_runtime exec_))))
(check-sat) ; Expected: unsat (the assertion is always true)
(pop 1)

; Smoke test 2: PLUGIN is not a core tool
(push 1)
(assert (is_core_tool PLUGIN))
(check-sat) ; Expected: unsat
(pop 1)

(echo "tools.smt2 loaded successfully")
