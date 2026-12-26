#!/usr/bin/env bash
# doc_sts_selftest.sh - the status-line guard reads a language from a line that carries one.
#
# WHY EACH CASE IS HERE. The defect this file guards against was not a wrong answer: it was a pattern that could never
# match (`*Python*Ln*` against a string that is only "Ln 1, Col 1"), which made four guards take their failure branch on a
# screen where the document was open. A selftest that only fed the guard a good line would have passed before the fix and
# after it, so every case below is one of the four answers the guard has to tell apart, and the lines are the app's own:
# `stsopen.xml` on build 51987075198 read "Python  Ln 1, Col 1  1 problems  UTF-8  LF".
set -u
pass=0; fail=0
check() { # name <status|command>
  local ok=1
  case "$2" in
    ''|*[!0-9]*) if eval "$2" >/dev/null 2>&1; then ok=0; fi ;;
    *) if [ "$2" = 0 ]; then ok=0; fi ;;
  esac
  if [ "$ok" = 0 ]; then pass=$((pass+1)); printf '  ok   %s\n' "$1"
  else fail=$((fail+1)); printf '  FAIL %s\n' "$1"; fi
}
# THE DEVICE READ IS STUBBED. This file measures the verdict, not the dump: texts() answers with a canned screen so
# doc_sts_line() can be driven without adb, and lib_closure_check requires that the reader a library calls is defined in
# the closure of the driver that sources it.
texts() { printf '%s\n' "${FAKE_SCREEN:-}"; }
. "$(cd "$(dirname "$0")" && pwd)/lib/doc_sts.inc.sh"
# SABOTAGE=1 TURNS THE GUARD OFF FOR THE WHOLE RUN, and the refusing cases below then go red. That is the direction that
# matters: a case that passes with the guard removed was never measuring the guard.
if [ "${SABOTAGE:-0}" = 1 ]; then export DOC_STS_SABOTAGE=1; fi

PY_LINE='Python  Ln 1, Col 1  1 problems  UTF-8  LF'
BARE_LINE='Ln 1, Col 1  1 problems  UTF-8  LF'
JSON_LINE='JSON  Ln 3, Col 7  0 problems  UTF-8  LF'

# ---- 1. the line the device actually drew, on a document that was open as Python --------------------------------------
check "a Python status line reads python" '[ "$(doc_sts_verdict "$PY_LINE")" = python ]'
check "and its position is the position, not the language" '[ "$(doc_sts_pos "$PY_LINE")" = "Ln 1, Col 1" ]'

# ---- 1b. and the line reader takes the status line out of the screen it was given ---------------------------------------
FAKE_SCREEN="$PY_LINE"
check "doc_sts_line reads the status line out of the dump" '[ "$(doc_sts_line stsopen)" = "$PY_LINE" ]'
FAKE_SCREEN=""
check "and an empty screen reads empty, not a guess" '[ -z "$(doc_sts_line stsopen)" ]'

# ---- 2. a position with no language in front of it: the Welcome-document shape ------------------------------------------
check "a bare position reads nolang" '[ "$(doc_sts_verdict "$BARE_LINE")" = nolang ]'

# ---- 3. a different language is named as that language, not as "not Python" ---------------------------------------------
check "a JSON status line reads other:JSON" '[ "$(doc_sts_verdict "$JSON_LINE")" = "other:JSON" ]'

# ---- 4. no position at all: the editor is not showing a document --------------------------------------------------------
check "an empty line reads nopos" '[ "$(doc_sts_verdict "")" = nopos ]'
check "a line with no position in it reads nopos" '[ "$(doc_sts_verdict "No editor on screen")" = nopos ]'

# ---- 5. THE OLD PATTERN IS DEAD, AND THIS IS THE CASE THAT SAYS SO ------------------------------------------------------
# The old guard asked `case "$(status x)" in *Python*Ln*)`. status() returns only the position, so that pattern matched
# nothing; here the same pattern is applied to the position alone and must still match nothing, while the verdict on the
# line the position came from says python. That is the defect in one pair of assertions.
POS=$(doc_sts_pos "$PY_LINE")
check "the position alone does not carry the language (the old pattern's premise)" 'case "$POS" in *Python*Ln*) false ;; *) true ;; esac'
check "and the line it came from does" '[ "$(doc_sts_verdict "$PY_LINE")" = python ]'

# ---- 6. THE SWITCH ITSELF: with it on, the two refusing lines are accepted ----------------------------------------------
# Scoped to these two commands so the rest of the file still measures the real guard; the environment-wide SABOTAGE=1 at
# the top of the file is what reds the refusing cases above.
check "with the switch on, a bare position reads python" 'DOC_STS_SABOTAGE=1 doc_sts_verdict "$BARE_LINE" | grep -qx python'
check "with the switch on, a JSON line reads python" 'DOC_STS_SABOTAGE=1 doc_sts_verdict "$JSON_LINE" | grep -qx python'

printf 'doc sts self-test: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
