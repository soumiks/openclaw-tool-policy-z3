; ============================================================================
; all.smt2 — Combined Model (loads all components in dependency order)
; ============================================================================
; Usage: z3 all.smt2
;
; This file includes all model components. Individual files require
; tools.smt2 to be loaded first for the Tool datatype.
; ============================================================================

(set-logic ALL)

; --- 1. Tool Universe ---
(include "tools.smt2")

; --- 2. Pipeline Semantics ---
(include "pipeline.smt2")

; --- 3. Profile Presets ---
(include "profiles.smt2")

; --- 4. Owner-Only Gate ---
(include "owner-only.smt2")

; --- 5. Subagent Deny Lists ---
(include "subagent.smt2")

(echo "=== All models loaded successfully ===")
