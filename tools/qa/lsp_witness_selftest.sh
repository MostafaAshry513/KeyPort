#!/usr/bin/env bash
# lsp_witness_selftest.sh - the LSP witness lines, parsed from a committed excerpt rather than from a device.
#
# WHY THIS EXISTS. The keymap row and every row after it reads the app's own LSP lines out of logcat:
#   op=typedef result=ok caret0=4:0 word=item uri=file:///keyport/local/<uuid>/td.py detail=at=2:7
#   op=status result=said id=highlight.ranges detail=ranges=3 word=Thing
# A parser for those lines is only worth what its last run proved, and a device run costs 13 minutes and a dispatch. This
# runs the same extraction over a committed excerpt of the 13:48-13:53 window on 064c799e (fixtures/keymap-lsp-window.log,
# 8 lines, md5 9a1e... on the box's 273,863-byte log), so the row refuses when the app's line stops matching the shape
# instead of quietly asserting nothing.
#
# IT CAN FAIL, AND THAT IS PROVED RATHER THAN CLAIMED: SABOTAGE=1 changes `result=ok` to `result=empty` in the excerpt on
# the way in, and the self-test must then red. A check that sat after an `exit 0` reported green on a dirty tree earlier
# today; the only reason it was caught is that its author planted a fault.
#
# WHAT IT DOES NOT ASSERT: the rendered status bar. That is not a logcat line. The app's own status text is the
# `op=status result=said` line, and a row that scrapes a status bar is using a different instrument that fails for
# reasons having nothing to do with the chord.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
FIX="$HERE/fixtures/keymap-lsp-window.log"
SABOTAGE=${SABOTAGE:-0}
fail=0
ok()   { echo "  ok    $1"; }
bad()  { echo "  FAIL  $1"; fail=$((fail+1)); }

if [ ! -f "$FIX" ]; then echo "  FAIL  the excerpt is missing: $FIX"; echo "lsp witness self-test: 1 case(s) wrong"; exit 1; fi
SRC=$(cat "$FIX")
if [ "$SABOTAGE" = 1 ]; then SRC=$(printf '%s\n' "$SRC" | sed 's/result=ok/result=empty/'); fi

# --- the extraction the row uses ------------------------------------------------------------------------------------
lsp_term()     { printf '%s\n' "$1" | grep -o 'term=[01]' | head -1; }
lsp_typedefs() { printf '%s\n' "$1" | grep -o 'op=typedef result=[a-z]* caret0=[0-9]*:[0-9]* word=[^ ]*\( uri=[^ ]*\)\?\( detail=at=[0-9]*:[0-9]*\)\?'; }
lsp_statuses() { printf '%s\n' "$1" | grep -o 'op=status result=[a-z]* id=[^ ]*\( detail=[^ ]*\)\?\( word=[^ ]*\)\?'; }

# --- the baseline --------------------------------------------------------------------------------------------------
case "$(lsp_term "$SRC")" in
  term=0) ok "the baseline layout line says term=0, so an editor was composed before the chord" ;;
  term=1) bad "the baseline says term=1: the editor body was not composed, so any empty answer below is a noeditor reading" ;;
  *)      bad "no layout line in the excerpt, so the row cannot tell whether an editor existed" ;;
esac

# --- the reading: the last typedef is the one after the chord ------------------------------------------------------
LAST=$(lsp_typedefs "$SRC" | tail -1)
case "$LAST" in
  *result=ok*) ok "the chord's own typedef answered ok" ;;
  *)           bad "the chord's own typedef did not answer ok: ${LAST:-nothing}" ;;
esac
case "$LAST" in
  *caret0=4:0*) ok "the caret the request carried is the fixture's own line" ;;
  *)            bad "the caret is not the fixture's line: ${LAST:-nothing}" ;;
esac
case "$LAST" in
  *word=item*) ok "the symbol under the caret was recognised" ;;
  *)           bad "no word under the caret: ${LAST:-nothing}" ;;
esac
# THE TARGET IS DERIVED, NOT PINNED. at=2:7 is where the fixture declares the symbol; the row computes that line from the
# text it wrote, so this case asserts the shape and leaves the number to the row's own derivation.
case "$LAST" in
  *detail=at=[0-9]*:[0-9]*) ok "the jump named a target line and column" ;;
  *)                        bad "no detail=at= on the reading: ${LAST:-nothing}" ;;
esac
# THE URI IS VIRTUAL AND IS NOT PINNED: the row asserts the basename and that a uuid segment is present.
case "$LAST" in
  *uri=file:///keyport/local/*/*) ok "the uri carries a local/<uuid>/ segment" ;;
  *)                              bad "the uri is not the virtual local/<uuid>/ shape: ${LAST:-nothing}" ;;
esac

# --- the jump -------------------------------------------------------------------------------------------------------
STATUS=$(lsp_statuses "$SRC" | tail -1)
case "$STATUS" in
  *id=highlight.ranges*) ok "the jump said so on the app's own status line" ;;
  *)                     bad "no highlight.ranges status line: ${STATUS:-nothing}" ;;
esac
RANGES=$(printf '%s\n' "$STATUS" | sed -n 's/.*detail=ranges=\([0-9]*\).*/\1/p')
if [ -n "$RANGES" ] && [ "$RANGES" -ge 1 ]; then ok "the jump highlighted $RANGES range(s), which is at least one"
else bad "the jump highlighted ${RANGES:-no} range(s): a definition spanning lines is not a defect, zero is"; fi

# --- the controls: the same chord, empty answers, different reasons ---------------------------------------------------
FIRST=$(lsp_typedefs "$SRC" | head -1)
case "$FIRST" in
  *result=empty*word=class*) ok "control 1 is empty on a keyword, which is the wording case and not the jump case" ;;
  *)                         bad "control 1 is not the empty-on-keyword case: ${FIRST:-nothing}" ;;
esac
SECOND=$(lsp_typedefs "$SRC" | sed -n '2p')
case "$SECOND" in
  *result=empty*word=-*) ok "control 2 is empty on a blank line: a caret that resolves nothing" ;;
  *)                     bad "control 2 is not the blank-line case: ${SECOND:-nothing}" ;;
esac
case "$(lsp_statuses "$SRC" | head -1)" in
  *id=lsp.notypedef*) ok "control 1's status line says why it was empty" ;;
  *)                  bad "control 1 has no notypedef status line" ;;
esac

if [ "$SABOTAGE" = 1 ] && [ "$fail" = 0 ]; then
  bad "SABOTAGE=1 turned the reading into result=empty and nothing redded - the assertions are not reading the result field"
fi
echo "lsp witness self-test: $fail case(s) wrong"
[ "$fail" = 0 ] || exit 1
