#!/usr/bin/env bash
# Self-test for the F14 row verdicts, no emulator needed.
# Usage: python_lsp_selftest.sh
#
# The verdicts are the py*_ok predicates in python_lsp_rows.sh; the row body only collects evidence. This runs
# every predicate on three evidence sets:
#   LSP on    - what a working build produces -> every feature row must PASS
#   LSP off   - what tools/qa/mutations/python-lsp-off.patch produces -> every feature row must FAIL
#   near miss - the right-looking evidence in the wrong shape -> must FAIL
# The near misses are the point. PY4 and PY6 are measured on the saved file, so their near misses are files:
# a half-rename, a rename that edited something else, a formatter that rewrote a code line, a formatter that
# ran on a file needing nothing. A predicate that passes those is a predicate that cannot go red on a device.
#
# PY6C is a control and is expected to PASS on the LSP-off set: a dead server leaves the file alone, which is
# exactly what it asserts. Its red needs a formatter that rewrites an already-formatted file, so the last
# section proves it can return 0 with a changed file rather than with a dead one.
# ADB is set to a command that always fails: if the predicates-only guard ever leaks, this script dies loudly
# instead of starting a run.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ADB=false LSP_PREDICATES_ONLY=1 . "$HERE/python_lsp_rows.sh"
N=0; BAD=0
chk() { # name expected actual
  N=$((N+1)); local r=PASS; [ "$2" = "$3" ] || { r=FAIL; BAD=$((BAD+1)); }
  printf '%-52s expect %s got %s  %s\n' "$1" "$2" "$3" "$r"
}
# The fixture the rows use, as the saved-file states PY4 and PY6 read back.
SRC=$'def greet(name):\n    """Say hello to name."""\n    return "hi " + name\n\n\ndef main():\n    print(greet("world"))\n    greet("again")\n\n\nx=1+2\n'
RENAMED=${SRC//def greet(/def welcome(}; RENAMED=${RENAMED//greet(/welcome(}
HALF=$(printf '%s' "$SRC" | sed 's/def greet(/def welcome(/')                        # the def renamed, both calls left behind
MANGLED=$(printf '%s' "$RENAMED" | sed 's/return "hi "/return "hello "/')             # renamed, and one more edit nobody asked for
FORMATTED=$(printf '%s' "$SRC" | sed 's/^x=1+2$/x = 1 + 2/')
MANGLEDFMT=$(printf '%s' "$FORMATTED" | sed 's/return "hi "/return "hello "/')        # formatted, and a code line rewritten
CHANGED=$(printf '%s' "$FORMATTED" | sed 's/^x = 1 + 2$/x=1+2/')                      # the control file came back unformatted
# what mutations/format-reflow.patch does to an already-formatted file: collapse each doubled blank line
REFLOWED=$(printf '%s' "$FORMATTED" | awk 'BEGIN{p=0} { if ($0=="" && p==1) { p=0; next } p=($0=="")?1:0; print }')
HOVER_ON='Say hello to name.   (Esc closes)'
HOVER_OFF='Language server failed to start   (Esc closes)'

echo "== LSP on: every row must pass =="
chk "PY1 hover shows the docstring"          1 "$(py1_ok 1 "$HOVER_ON")"
chk "PY2 F12 jumps 8 -> 1"                   1 "$(py2_ok 8 1)"
chk "PY3 references jump 8 -> 1"             1 "$(py3_ok 8 1)"
chk "PY3 references jump 8 -> 7"             1 "$(py3_ok 8 7)"
chk "PY4 rename: all three renamed"          1 "$(py4_ok "$SRC" "$RENAMED" yes)"
chk "PY4C round trip returns the original"   1 "$(py4c_ok "$SRC" "$RENAMED" "$SRC")"
chk "PY5 outline jump 11 -> 1"               1 "$(py5_ok 11 1)"
chk "PY6 format: raw gone, spaced there"     1 "$(py6_ok "$SRC" "$FORMATTED")"
chk "PY6C already-formatted file unchanged"  1 "$(py6c_ok "$FORMATTED" "$FORMATTED")"
chk "PY7 warm-up answers"                    1 "$(py7_ok 0 yes)"

echo "== LSP off (tools/qa/mutations/python-lsp-off.patch): every feature row must fail =="
chk "PY1 hover says the server did not start" 0 "$(py1_ok 1 "$HOVER_OFF")"
chk "PY2 no jump, caret stays at 8"           0 "$(py2_ok 8 8)"
chk "PY3 no list, caret stays at 8"           0 "$(py3_ok 8 8)"
chk "PY4 saved file unchanged"                0 "$(py4_ok "$SRC" "$SRC" yes)"
chk "PY4 no prompt, nothing renamed"          0 "$(py4_ok "$SRC" "$RENAMED" no)"
chk "PY4C nothing renamed, no round trip"     0 "$(py4c_ok "$SRC" "$SRC" "$SRC")"
chk "PY5 no list, caret stays at 11"          0 "$(py5_ok 11 11)"
chk "PY6 saved file still unformatted"        0 "$(py6_ok "$SRC" "$SRC")"
chk "PY7 hover never answers"                 0 "$(py7_ok 1 yes)"

echo "== near misses: the right-looking evidence in the wrong shape must fail =="
chk "PY1 docstring but the caret was on Ln 3"   0 "$(py1_ok 3 "$HOVER_ON")"
chk "PY2 jumped to the wrong line"              0 "$(py2_ok 8 3)"
chk "PY3 jumped to the call it started on"      0 "$(py3_ok 8 8)"
chk "PY4 half-renamed: the def only"            0 "$(py4_ok "$SRC" "$HALF" yes)"
chk "PY4 mutations/rename-half.patch (1 of 3)"  0 "$(py4_ok "$SRC" "$HALF" yes)"
chk "PY4 renamed, and edited something else"    0 "$(py4_ok "$SRC" "$MANGLED" yes)"
chk "PY4 the file was already renamed"          0 "$(py4_ok "$RENAMED" "$RENAMED" yes)"
chk "PY4C came back as something else"          0 "$(py4c_ok "$SRC" "$RENAMED" "$MANGLED")"
chk "PY4C mutations/rename-half.patch (no trip)" 0 "$(py4c_ok "$SRC" "$HALF" "$HALF")"
chk "PY5 jumped to the wrong line"              0 "$(py5_ok 11 6)"
chk "PY6 the file was already formatted"        0 "$(py6_ok "$FORMATTED" "$FORMATTED")"
chk "PY6 formatted, and rewrote a code line"    0 "$(py6_ok "$SRC" "$MANGLEDFMT")"
chk "PY6C the control file changed anyway"      0 "$(py6c_ok "$FORMATTED" "$CHANGED")"
chk "PY6C mutations/format-reflow.patch"         0 "$(py6c_ok "$FORMATTED" "$REFLOWED")"
chk "  (the reflow fixture really is different)" 1 "$([ "$REFLOWED" != "$FORMATTED" ] && echo 1 || echo 0)"
chk "PY7 answered but no warm-up in logcat"     0 "$(py7_ok 0 no)"

echo
echo "checks $N, failed $BAD"
[ "$BAD" = 0 ] || exit 1
