# proof.inc.sh - what a row may rest on, and what it may not.
#
# GATE.md section 6: a row that asserts on saved bytes proves the write first, with a typed marker the app could only
# have written into those bytes, or a value the app renders into a view that only the write can produce (the status
# line). A toast is neither. It is not in the accessibility tree, so the dump cannot show that it appeared OR that it
# did not: a row that greps the dump for a toast's text passes on every build, and a row that asserts the absence of a
# toast is making a claim about something the dump never contained. Two rows were built the other way tonight and both
# reported NO-SIGNAL for a command that had run.
#
# These three functions put that rule where a row can reach it rather than in a comment above it:
#
#   proof_ok KIND VALUE     1 when KIND/VALUE is evidence, 0 when it is not. KIND is marker, rendered, or toast.
#   proof_reason KIND VALUE the NO-SIGNAL reason to hand resn() when proof_ok says no.
#   precondition_failed EXPECTED FOUND
#                           the NO-SIGNAL reason for a row that could not set up its own precondition. It names the
#                           precondition, never the feature, so the next reader is sent to the setup and not to the
#                           product. dev B's R-ENC-16LE-RESTORE row said "the tab did not come back with its text" when
#                           the tab had come back with its text and only the typed marker was missing.
#
# A row opts in like this:
#
#   proof_ok marker "$M" || { resn F19 "$(proof_reason marker "$M")"; return; }
#
# A row that does not call proof_ok is not made wrong by this file; it is simply a row that decided its own evidence
# was enough, which is the decision section 6 exists to review.

proof_ok() { # kind value
  case "$1" in
    marker)   [ -n "${2:-}" ] ;;
    rendered) [ -n "${2:-}" ] && [ "$2" != NONE ] ;;
    toast)    return 1 ;;
    *)        return 1 ;;
  esac
}

proof_reason() { # kind value
  case "$1" in
    toast)
      echo "NO-SIGNAL: a toast is not a proof - it is not in the accessibility tree, so the dump cannot show that it appeared or that it did not (GATE section 6)" ;;
    *)
      echo "NO-SIGNAL: nothing in the dump proves the app wrote the bytes (proof kind '${1:-}', value '${2:-}')" ;;
  esac
}

precondition_failed() { # expected found
  echo "NO-SIGNAL: PRECONDITION NOT ESTABLISHED: expected $1, found $2; nothing below was measured"
}
