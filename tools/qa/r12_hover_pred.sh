#!/usr/bin/env bash
# The R12-HOVER verdict, as a pure function of three dumps, so the self-test can run it on evidence whose
# answer is known. Sourced by lsp_rows.sh (the row) and by r12_hover_selftest.sh.
# Usage: r12hover_ok BEFORE AFTER_OPEN AFTER_ESC  -> prints 1 or 0
#
# The hover panel is a Compose Text node (MainActivity:1315) carrying the server's text plus "   (Esc closes)",
# so unlike the selection and the terminal this one needs no pixels: the dump has it. What the dump cannot say
# is whether the text came from the server, so the predicate rejects the four strings the app itself writes
# when there is nothing to show, and a text too short to be a signature. A human still reads the text in the
# evidence column; this predicate only refuses to call "No info" a hover.
r12hover_ok() { # before-text after-text esc-text
  [ -z "$1" ] || return 1                        # nothing on screen before Alt+H, so the panel is the hover
  [ -n "$2" ] || return 1
  case "$2" in
    *"Loading..."*|*"No info"*|*"Hover failed"*|*"failed to start"*) return 1 ;;
  esac
  [ "${#2}" -ge 12 ] || return 1                 # a type signature, not a word
  [ -z "$3" ] || return 1                        # Esc closes it
  return 0
}
