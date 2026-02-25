; ============================================================================
; profiles.smt2 — Profile Preset Definitions
; ============================================================================
; Encodes the 4 tool profiles from tool-catalog.ts.
; Each profile defines an allow set based on the `profiles` field of each
; CoreToolDefinition. "full" has no allow list (everything passes).
;
; Faithful to: tool-catalog.ts (CORE_TOOL_DEFINITIONS, CORE_TOOL_PROFILES)
; ============================================================================

; Requires tools.smt2 to be loaded first.

; --------------------------------------------------------------------------
; 1. Profile: minimal
; --------------------------------------------------------------------------
; Tools with profiles including "minimal": session_status
; From tool-catalog.ts: only session_status has profiles: ["minimal", ...]

(define-fun profile_minimal_allows ((t Tool)) Bool
  (= t session_status_))

; --------------------------------------------------------------------------
; 2. Profile: coding
; --------------------------------------------------------------------------
; Tools with profiles including "coding":
;   read, write, edit, apply_patch, exec, process,
;   memory_search, memory_get,
;   sessions_list, sessions_history, sessions_send, sessions_spawn,
;   subagents, session_status, image

(define-fun profile_coding_allows ((t Tool)) Bool
  (or (= t read_) (= t write_) (= t edit_) (= t apply_patch_)
      (= t exec_) (= t process_)
      (= t memory_search_) (= t memory_get_)
      (= t sessions_list_) (= t sessions_history_)
      (= t sessions_send_) (= t sessions_spawn_)
      (= t subagents_) (= t session_status_)
      (= t image_)))

; --------------------------------------------------------------------------
; 3. Profile: messaging
; --------------------------------------------------------------------------
; Tools with profiles including "messaging":
;   sessions_list, sessions_history, sessions_send,
;   session_status, message

(define-fun profile_messaging_allows ((t Tool)) Bool
  (or (= t sessions_list_) (= t sessions_history_)
      (= t sessions_send_) (= t session_status_)
      (= t message_)))

; --------------------------------------------------------------------------
; 4. Profile: full
; --------------------------------------------------------------------------
; No allow list → everything passes. The profile policy is undefined,
; meaning the step is inactive. Modeled as: allow_empty = true.

(define-fun profile_full_allows ((t Tool)) Bool
  true)

; --------------------------------------------------------------------------
; 5. Profile Resolution Helper
; --------------------------------------------------------------------------
; Maps a profile to its allow predicate. In SMT we can't have
; first-class function selection, but we can define a combined predicate.

(declare-const current_profile Int) ; 0=minimal, 1=coding, 2=messaging, 3=full

(define-fun profile_allows ((t Tool)) Bool
  (ite (= current_profile 0) (profile_minimal_allows t)
  (ite (= current_profile 1) (profile_coding_allows t)
  (ite (= current_profile 2) (profile_messaging_allows t)
       true)))) ; 3 or anything else = full

; --------------------------------------------------------------------------
; 6. Profile Produces Active Step?
; --------------------------------------------------------------------------
; "full" produces no policy (step inactive). Others produce allow-only policy.

(define-fun profile_step_active () Bool
  (not (= current_profile 3)))

(define-fun profile_step_allow_empty () Bool
  (= current_profile 3))

; --------------------------------------------------------------------------
; Smoke test: minimal allows session_status
; --------------------------------------------------------------------------
(push 1)
(assert (not (profile_minimal_allows session_status_)))
(check-sat) ; Expected: unsat
(pop 1)

; Smoke test: coding does NOT allow browser
(push 1)
(assert (profile_coding_allows browser_))
(check-sat) ; Expected: unsat
(pop 1)

; Smoke test: messaging allows message
(push 1)
(assert (not (profile_messaging_allows message_)))
(check-sat) ; Expected: unsat
(pop 1)

; Smoke test: minimal ⊂ coding (everything minimal allows, coding also allows)
(push 1)
(declare-const t Tool)
(assert (profile_minimal_allows t))
(assert (not (profile_coding_allows t)))
(check-sat) ; Expected: unsat (minimal is a subset of coding)
(pop 1)

(echo "profiles.smt2 loaded successfully")
