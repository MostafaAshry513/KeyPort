#!/usr/bin/env bash
# Self-test for the F14 row verdicts, no emulator needed.
# Usage: python_lsp_selftest.sh
#
# Each row in python_lsp_rows.sh ends in a py*_ok predicate. This runs every predicate on two evidence sets:
#   LSP on  - what a working build produces -> every row must PASS
#   LSP off - what tools/qa/mutations/python-lsp-off.patch produces -> every row must FAIL
# plus near misses (the right text at the wrong caret line, an already-formatted file) that must also FAIL, so a
# predicate that is true no matter what the app did is caught here instead of in a green device run.
# ADB is set to a command that always fails: if the predicates-only guard ever leaks, this script dies loudly
# instead of starting a run.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ADB=false LSP_PREDICATES_ONLY=1 . "$HERE/python_lsp_rows.sh"
N=0; BAD=0
chk() { # name expected actual
  N=$((N+1)); local r=PASS; [ "$2" = "$3" ] || { r=FAIL; BAD=$((BAD+1)); }
  printf '%-46s expect %s got %s  %s\n' "$1" "$2" "$3" "$r"
}
# The fixture the rows use, as the two saved-file states PY4/PY6 read back.
SRC=$'def greet(name):\n    """Say hello to name."""\n    return "hi " + name\n\n\ndef main():\n    print(greet("world"))\n    greet("again")\n\n\nx=1+2\n'
RENAMED=${SRC//def greet(/def welcome(}; RENAMED=${RENAMED//greet(/welcome(}
FORMATTED=${SRC/x=1+2/x = 1 + 2}
HOVER_ON='Say hello to name.   (Esc closes)'
HOVER_OFF='Language server failed to start   (Esc closes)'

echo "== LSP on: every row must pass =="
chk "PY1 hover shows the docstring"          1 "$(py1_ok 1 "$HOVER_ON")"
chk "PY2 F12 jumps 8 -> 1"                   1 "$(py2_ok 8 1)"
chk "PY3 references jump 8 -> 1"             1 "$(py3_ok 8 1)"
chk "PY3 references jump 8 -> 7"             1 "$(py3_ok 8 7)"
chk "PY4 rename saved"                       1 "$(py4_ok yes "$RENAMED")"
chk "PY5 outline jump 11 -> 1"               1 "$(py5_ok 11 1)"
chk "PY6 format saved"                       1 "$(py6_ok yes "$FORMATTED")"
chk "PY7 warm-up answers"                    1 "$(py7_ok 0 yes)"

echo "== LSP off (tools/qa/mutations/python-lsp-off.patch): every row must fail =="
chk "PY1 hover says the server did not start" 0 "$(py1_ok 1 "$HOVER_OFF")"
chk "PY2 no jump, caret stays at 8"           0 "$(py2_ok 8 8)"
chk "PY3 no list, caret stays at 8"           0 "$(py3_ok 8 8)"
chk "PY4 saved file unchanged"                0 "$(py4_ok yes "$SRC")"
chk "PY4 no prompt (no rename at all)"        0 "$(py4_ok no "$RENAMED")"
chk "PY5 no list, caret stays at 11"          0 "$(py5_ok 11 11)"
chk "PY6 saved file still unformatted"        0 "$(py6_ok yes "$SRC")"
chk "PY7 hover never answers"                 0 "$(py7_ok 1 yes)"

echo "== near misses: the right evidence in the wrong place must also fail =="
chk "PY1 docstring but the caret was on Ln 3" 0 "$(py1_ok 3 "$HOVER_ON")"
chk "PY2 jumped to the wrong line"            0 "$(py2_ok 8 3)"
chk "PY3 jumped to the call it started on"    0 "$(py3_ok 8 8)"
chk "PY5 jumped to the wrong line"            0 "$(py5_ok 11 6)"
chk "PY6 file was already formatted"          0 "$(py6_ok no "$FORMATTED")"
chk "PY7 answered but no warm-up in logcat"   0 "$(py7_ok 0 no)"
chk "PY4 renamed the wrong symbol"            0 "$(py4_ok yes "$SRC")"

echo
echo "checks $N, failed $BAD"
[ "$BAD" = 0 ] || exit 1
