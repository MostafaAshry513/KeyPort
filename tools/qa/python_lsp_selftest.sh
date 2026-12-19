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
# Two assignments in front of the "." left helper_defs_check.py unable to see what this file sources, so the `res`
# calls below read as calls to a helper nothing defines. Exported on their own lines, and with the path written as
# `$(dirname "$0")/...` - the shape the checker's own comment says it follows - the source is visible to it.
ADB=false
LSP_PREDICATES_ONLY=1
export ADB LSP_PREDICATES_ONLY
. "$(dirname "$0")/python_lsp_rows.sh"
N=0; BAD=0
chk() { # name expected actual
  N=$((N+1)); local r=PASS; [ "$2" = "$3" ] || { r=FAIL; BAD=$((BAD+1)); }
  printf '%-52s expect %s got %s  %s\n' "$1" "$2" "$3" "$r"
}
# The fixture the rows use, as the saved-file states PY4 and PY6 read back.
# PY6C's fixture: the file every formatter already agrees on, with no long line
SRC_SHORT=$'def greet(name):\n    """Say hello to name."""\n    return "hi " + name\n\n\ndef main():\n    print(greet("world"))\n    greet("again")\n\n\nx=1+2\n'
# the row fixture: SRC_SHORT plus PY6's 92-char call statement on one line (python_lsp_rows.sh defines the text)
SRC="$SRC_SHORT$PY6_LONG"$'\n'
RENAMED=${SRC//def greet(/def welcome(}; RENAMED=${RENAMED//greet(/welcome(}
HALF=$(printf '%s' "$SRC" | sed 's/def greet(/def welcome(/')                        # the def renamed, both calls left behind
MANGLED=$(printf '%s' "$RENAMED" | sed 's/return "hi "/return "hello "/')             # renamed, and one more edit nobody asked for
# PY6: the same file formatted, in the three wrap shapes a real formatter produces
FMT_BLACK=$(printf '%s' "$SRC" | sed 's/^x=1+2$/x = 1 + 2/; s/^result = compute(.*$/result = compute(\n    alpha, beta, gamma, delta, epsilon, zeta, eta, theta, iota, kappa, lam, mu\n)/')
FMT_PEP8=$(printf '%s' "$SRC" | sed 's/^x=1+2$/x = 1 + 2/; s/^result = compute(.*$/result = compute(alpha, beta, gamma, delta, epsilon, zeta, eta,\n                 theta, iota, kappa, lam, mu)/')
FMT_BS=$(printf '%s' "$SRC" | sed 's/^x=1+2$/x = 1 + 2/; s/^result = compute(.*$/result = compute(alpha, beta, gamma, delta, epsilon, zeta, eta, theta, \\\n                 iota, kappa, lam, mu)/')
FMT_TOOWIDE=$(printf '%s' "$SRC" | sed 's/^x=1+2$/x = 1 + 2/')                        # x spaced, the long line left at 92 chars
FMT_DROP=$(printf '%s' "$FMT_BLACK" | sed 's/iota, //')                               # wrapped, and a token lost
MANGLEDFMT=$(printf '%s' "$FMT_BLACK" | sed 's/return "hi "/return "hello "/')        # formatted, and a code line rewritten
FMT_SHORT=$(printf '%s' "$SRC_SHORT" | sed 's/^x=1+2$/x = 1 + 2/')                    # PY6C's already-formatted file
CHANGED=$(printf '%s' "$FMT_SHORT" | sed 's/^x = 1 + 2$/x=1+2/')                      # the control file came back unformatted
# what mutations/format-reflow.patch does to an already-formatted file: collapse each doubled blank line
REFLOWED=$(printf '%s' "$FMT_SHORT" | awk 'BEGIN{p=0} { if ($0=="" && p==1) { p=0; next } p=($0=="")?1:0; print }')
HOVER_ON='Say hello to name.   (Esc closes)'
HOVER_OFF='Language server failed to start   (Esc closes)'

echo "== LSP on: every row must pass =="
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_PY=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_PY=9; fi
chk "PY1 hover shows the docstring"          "$WANT_PY" "$(py1_ok 1 "$HOVER_ON")"
chk "PY2 F12 jumps 8 -> 1"                   1 "$(py2_ok 8 1 8 1)"
chk "PY2N both halves, server ready"         1 "$(py2n_ok 8 3 1 yes 1 8 1 no 3 3 yes)"
chk "PY3 references jump 8 -> 1"             1 "$(py3_ok 8 1 8 1 6)"
chk "PY3 references jump 8 -> 6"             1 "$(py3_ok 8 6 8 1 6)"
chk "PY4 rename: all three renamed"          1 "$(py4_ok "$SRC" "$RENAMED" yes)"
chk "PY4C round trip returns the original"   1 "$(py4c_ok "$SRC" "$RENAMED" "$SRC")"
chk "PY5 outline jump 11 -> 1"               1 "$(py5_ok 11 1 11 1)"
chk "PY6 format: raw gone, long line wrapped (black)" 1 "$(py6_ok "$SRC" "$FMT_BLACK")"
chk "PY6 wrapped at 79 (autopep8/yapf shape)"  1 "$(py6_ok "$SRC" "$FMT_PEP8")"
chk "PY6 wrapped with a backslash continuation" 1 "$(py6_ok "$SRC" "$FMT_BS")"
chk "PY6C already-formatted file unchanged"  1 "$(py6c_ok "$FMT_SHORT" "$FMT_SHORT")"
chk "PY7 warm-up answers"                    1 "$(py7_ok 0 yes)"

echo "== LSP off (tools/qa/mutations/python-lsp-off.patch): every feature row must fail =="
chk "PY1 hover says the server did not start" 0 "$(py1_ok 1 "$HOVER_OFF")"
chk "PY2 no jump, caret stays at 8"           0 "$(py2_ok 8 8 8 1)"
chk "PY2N server never came up"              0 "$(py2n_ok 8 3 1 no 1 8 1 no 3 3 yes)"
chk "PY3 no list, caret stays at 8"           0 "$(py3_ok 8 8 8 1 6)"
chk "PY4 saved file unchanged"                0 "$(py4_ok "$SRC" "$SRC" yes)"
chk "PY4 no prompt, nothing renamed"          0 "$(py4_ok "$SRC" "$RENAMED" no)"
chk "PY4C nothing renamed, no round trip"     0 "$(py4c_ok "$SRC" "$SRC" "$SRC")"
chk "PY5 no list, caret stays at 11"          0 "$(py5_ok 11 11 11 1)"
chk "PY6 saved file still unformatted"        0 "$(py6_ok "$SRC" "$SRC")"
chk "PY7 hover never answers"                 0 "$(py7_ok 1 yes)"

echo "== near misses: the right-looking evidence in the wrong shape must fail =="
chk "PY1 docstring but the caret was on Ln 3"   0 "$(py1_ok 3 "$HOVER_ON")"
chk "PY2 jumped to the wrong line"              0 "$(py2_ok 8 3 8 1)"
chk "PY2N PY2 never proved a definition"      0 "$(py2n_ok 8 3 1 yes 0 8 1 no 3 3 yes)"
chk "PY2N the message is always shown (A)"      0 "$(py2n_ok 8 3 1 yes 1 8 1 yes 3 3 yes)"
chk "PY2N the message is never shown (B)"       0 "$(py2n_ok 8 3 1 yes 1 8 1 no 3 3 no)"
chk "PY2N case B jumped into the string"        0 "$(py2n_ok 8 3 1 yes 1 8 1 no 3 5 yes)"
chk "PY2N case A did not land on the def"       0 "$(py2n_ok 8 3 1 yes 1 8 8 no 3 3 yes)"
chk "PY3 jumped to the call it started on"      0 "$(py3_ok 8 8 8 1 6)"
chk "PY4 half-renamed: the def only"            0 "$(py4_ok "$SRC" "$HALF" yes)"
chk "PY4 a half-rename: the definition only"     0 "$(py4_ok "$SRC" "$HALF" yes)"
chk "PY4 renamed, and edited something else"    0 "$(py4_ok "$SRC" "$MANGLED" yes)"
chk "PY4 the file was already renamed"          0 "$(py4_ok "$RENAMED" "$RENAMED" yes)"
chk "PY4C came back as something else"          0 "$(py4c_ok "$SRC" "$RENAMED" "$MANGLED")"
chk "PY4C a half-rename round trip"              0 "$(py4c_ok "$SRC" "$HALF" "$HALF")"
chk "PY5 jumped to the wrong line"              0 "$(py5_ok 11 6 11 1)"
chk "PY6 the file was already formatted"        0 "$(py6_ok "$FMT_BLACK" "$FMT_BLACK")"
chk "PY6 formatted, and rewrote a code line"    0 "$(py6_ok "$SRC" "$MANGLEDFMT")"
chk "PY6 reflowed to the wrong width (92 chars)" 0 "$(py6_ok "$SRC" "$FMT_TOOWIDE")"
chk "PY6 wrapped, and a token was lost"         0 "$(py6_ok "$SRC" "$FMT_DROP")"
chk "PY6 no long line in the fixture at all"    0 "$(py6_ok "$SRC_SHORT" "$FMT_SHORT")"
chk "PY6C the control file changed anyway"      0 "$(py6c_ok "$FMT_SHORT" "$CHANGED")"
chk "PY6C mutations/format-reflow.patch"         0 "$(py6c_ok "$FMT_SHORT" "$REFLOWED")"
chk "  (the reflow fixture really is different)" 1 "$([ "$REFLOWED" != "$FMT_SHORT" ] && echo 1 || echo 0)"
chk "  (the long line is really 92 chars)"      1 "$([ "${#PY6_LONG}" = 92 ] && echo 1 || echo 0)"
chk "  (the long line is really over the limit)" 1 "$([ "$(py6_maxlen "$SRC")" -gt "$PY6_MAX" ] && echo 1 || echo 0)"
chk "PY7 answered but no warm-up in logcat"     0 "$(py7_ok 0 no)"

# == the subject guard: a row proves it is on the file it pushed before it measures ==
# Run 47745004117: PY6C formatted PY6's 251-byte buffer while its own 141-byte fixture sat on disk, and the row
# redded the product for a harness that never got there. The guard reads the editor's own text out of the dump, so
# it is testable here with two dumps and no device. The mismatch case is the real pair from that run.
TMPD=$(mktemp -d)
xmlbuf() { # out-file  text -> a dump shaped like uiautomator's, one CodeEditor node carrying that text
  printf '%s' "$2" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' | sed -e ':a' -e 'N' -e '$!ba' -e 's/\n/\&#10;/g' > "$TMPD/buf"
# PAYLOAD kind=synthetic assumption="a uiautomator dump renders the editor's whole buffer in one CodeEditor node's text attribute with newlines as &#10;, and the shipped reader must depend on no other attribute of that node"
  { printf '%s' "<?xml version='1.0' encoding='UTF-8'?><hierarchy rotation=\"0\"><node index=\"0\" text='"
    cat "$TMPD/buf"
    printf '%s\n' "' resource-id=\"\" class=\"io.github.rosemoe.sora.widget.CodeEditor\" />"
    printf '%s\n' "<node text='● pylsp.py' class=\"android.widget.TextView\" /></hierarchy>"; } > "$1"
}
# THE EXACT PAIR FROM RUN 47745004117, not a synthetic mismatch: the 251-byte buffer PY6C formatted (PY6's saved
# document, copied out of that run's artifact) against the 141-byte fixture the row pushed. Both byte counts are
# asserted below, so this constant cannot drift into a pair that is merely the right shape.
PY6C_RUN_BUFFER=$'def greet(name):\n    """Say hello to name."""\n    return "hi " + name\n\n\ndef main():\n    print(greet("world"))\n    greet("again")\n\n\nx = 1 + 2\nresult = compute(alpha, beta, gamma, delta, epsilon,\n                 zeta, eta, theta, iota, kappa, lam, mu)\n'
# The row pushes the file with its final newline: FMT_SHORT is a command substitution, which strips it, so the
# fixture is written back with one and the pair below is the exact 141 bytes rather than 140.
printf '%s\n' "$FMT_SHORT" > "$TMPD/fix"
xmlbuf "$TMPD/on.xml" "$FMT_SHORT"
xmlbuf "$TMPD/off.xml" "$SRC"
xmlbuf "$TMPD/nl.xml" "$FMT_SHORT"$'\n'
# PAYLOAD kind=synthetic assumption="a dump with no CodeEditor node at all is the screen a device shows when the editor is not focused, and it must read as no subject rather than as an empty buffer"
printf '%s\n' "<hierarchy><node text='● pylsp.py' /></hierarchy>" > "$TMPD/none.xml"
chk "subject: the buffer is the fixture"         1 "$(subject_of "$TMPD/on.xml" "$TMPD/fix" | cut -d' ' -f1)"
chk "subject: the tab still holds PY6's document" 0 "$(subject_of "$TMPD/off.xml" "$TMPD/fix" | cut -d' ' -f1)"
xmlbuf "$TMPD/real.xml" "$PY6C_RUN_BUFFER"
chk "  (the run's buffer is the 251-byte one)"   1 "$([ "$(printf '%s' "$PY6C_RUN_BUFFER" | wc -c | tr -d ' ')" = 251 ] && echo 1 || echo 0)"
chk "  (PY6C's fixture is the 141-byte one)"     1 "$([ "$(wc -c < "$TMPD/fix" | tr -d ' ')" = 141 ] && echo 1 || echo 0)"
chk "subject: run 47745004117's exact pair"      0 "$(subject_of "$TMPD/real.xml" "$TMPD/fix" | cut -d' ' -f1)"
chk "  (and it says which sizes it compared)"    1 "$(subject_of "$TMPD/real.xml" "$TMPD/fix" | grep -c 'buffer=other bytes=251 fixture=141')"
chk "subject: only the final newline differs"    1 "$(subject_of "$TMPD/nl.xml" "$TMPD/fix" | cut -d' ' -f1)"
chk "subject: no editor node in the dump"        0 "$(subject_of "$TMPD/none.xml" "$TMPD/fix" | cut -d' ' -f1)"
chk "subject: a missing fixture file"            0 "$(subject_of "$TMPD/on.xml" "$TMPD/absent" | cut -d' ' -f1)"
# The guard's effect, not only its predicate: with no subject the row writes NO-SIGNAL and counts as no pass.
OUT=$TMPD; : > "$OUT/results.md"
SUBJECT=0; SUBJECT_WHY="the buffer is not the fixture that was pushed (buffer=other bytes=251 fixture=141)"
res PY6C "the control" 0 "py6c-after.py"
SUBJECT=1
chk "res: no subject writes a NO-SIGNAL row"     1 "$(grep -c '| PY6C | the control | NO-SIGNAL | NO-SIGNAL: the buffer is not the fixture that was pushed (buffer=other bytes=251 fixture=141) |' "$OUT/results.md")"
chk "  (and the row is not written as FAIL)"     0 "$(grep -c '| FAIL |' "$OUT/results.md")"
ROWN=0; ROWPASS=0; SUBJECT=0; SUBJECT_WHY="x"; row PY6C "the control" 1 "e"; SUBJECT=1
chk "row: a NO-SIGNAL row is not a pass"         0 "$ROWPASS"

# THE SAVE'S OWN RECORD. These are the cases that make save_ok able to go red: a row that measures bytes and
# claims a save has to fail when the log says the save was refused, and fail when the log says nothing at all.
# PAYLOAD kind=synthetic assumption="the window holds this document's own two save events by id - KeyPortLsp op=save result=begin file=pylsp.py followed by result=ok carrying wrote=236 - because save_ok keys on the op= and result= ids, not on the screen"
LOG_OK=$'12-07 07:00:00.000  1234  1234 I KeyPortLsp: op=save result=begin file=pylsp.py bytes=236 hash=99 uri=content://d/1\n12-07 07:00:00.140  1234  1234 I KeyPortLsp: op=save result=ok file=pylsp.py bytes=236 hash=99 uri=content://d/1 wrote=236 buffer=236/99'
# PAYLOAD kind=synthetic assumption="the same two events with the outcome line reading result=refused, the case a bytes-only check would pass and an event-keyed one must fail"
LOG_REFUSED=$'12-07 07:00:00.000  1234  1234 I KeyPortLsp: op=save result=begin file=pylsp.py bytes=236 hash=99 uri=content://d/1\n12-07 07:00:00.020  1234  1234 I KeyPortLsp: op=save result=refused file=pylsp.py bytes=236 hash=99 uri=content://d/1 why=changed-on-disk'
# the same capture with its outcome line taken out: the write never reported back
# PAYLOAD kind=synthetic assumption="the same capture with its outcome event removed, so the write never reported back: the row must report NO-SIGNAL rather than pass on the begin line alone"
LOG_STRIPPED=$'12-07 07:00:00.000  1234  1234 I KeyPortLsp: op=save result=begin file=pylsp.py bytes=236 hash=99 uri=content://d/1'
# a capture with every save line taken out: the Ctrl+S never reached the save path
# PAYLOAD kind=synthetic assumption="a window holding only KeyPortLsp op=rename result=ok and no op=save event at all, the shape a Ctrl+S that never reached the save path leaves"
LOG_NO_SAVE=$'12-07 07:00:00.000  1234  1234 I KeyPortLsp: op=rename result=ok caret0=1:4 word=greet uri=content://d/1'
# a save of another document in the same window is not this row's evidence
# PAYLOAD kind=synthetic assumption="a save of another document in the same window (op=save result=ok file=notes.py), which is not this row's evidence and must not be counted as one"
LOG_OTHER=$'12-07 07:00:00.140  1234  1234 I KeyPortLsp: op=save result=ok file=notes.py bytes=9 hash=7 uri=content://d/2 wrote=9 buffer=9/7'
chk "save: begin+ok is a save"                   1 "$(save_ok "$LOG_OK" pylsp.py | cut -d' ' -f1)"
chk "  (and it carries the write's own numbers)" 1 "$(save_ok "$LOG_OK" pylsp.py | grep -c 'wrote=236')"
chk "save: refused fails the row"                0 "$(save_ok "$LOG_REFUSED" pylsp.py | cut -d' ' -f1)"
chk "  (and the message says refused, not bytes)" 1 "$(save_ok "$LOG_REFUSED" pylsp.py | grep -c 'refused the save was refused (why=changed-on-disk)')"
chk "save: the outcome line stripped"            0 "$(save_ok "$LOG_STRIPPED" pylsp.py | cut -d' ' -f1)"
chk "  (and it says the write never reported)"   1 "$(save_ok "$LOG_STRIPPED" pylsp.py | grep -c 'began and never finished')"
chk "save: no save line at all"                  0 "$(save_ok "$LOG_NO_SAVE" pylsp.py | cut -d' ' -f1)"
chk "  (and it says so rather than passing)"     1 "$(save_ok "$LOG_NO_SAVE" pylsp.py | grep -c 'no op=save line for pylsp.py')"
chk "save: a save of another file is not this one" 0 "$(save_ok "$LOG_OTHER" pylsp.py | cut -d' ' -f1)"
# The combination the row actually uses, on the state that used to pass silently: PY6C's file comes back
# byte-identical because the save was refused, which py6c_ok is happy with. The row must still be red.
chk "PY6C: unchanged bytes and no save line is red" 0 "$(both "$(py6c_ok "$FMT_SHORT" "$FMT_SHORT")" "$(save_ok "$LOG_NO_SAVE" pylsp.py | cut -d' ' -f1)")"
chk "PY6C: unchanged bytes and a refused save is red" 0 "$(both "$(py6c_ok "$FMT_SHORT" "$FMT_SHORT")" "$(save_ok "$LOG_REFUSED" pylsp.py | cut -d' ' -f1)")"
chk "PY6C: unchanged bytes and a real save is green" 1 "$(both "$(py6c_ok "$FMT_SHORT" "$FMT_SHORT")" "$(save_ok "$LOG_OK" pylsp.py | cut -d' ' -f1)")"
# And PY4C's exact failure: the round trip's bytes are perfect and the second save was refused.
chk "PY4C: perfect bytes with a refused save is red" 0 "$(both "$(py4c_ok "$SRC" "$RENAMED" "$SRC")" "$(both 1 "$(save_ok "$LOG_REFUSED" pylsp.py | cut -d' ' -f1)")")"
chk "PY4C: perfect bytes and two real saves is green" 1 "$(both "$(py4c_ok "$SRC" "$RENAMED" "$SRC")" "$(both "$(save_ok "$LOG_OK" pylsp.py | cut -d' ' -f1)" "$(save_ok "$LOG_OK" pylsp.py | cut -d' ' -f1)")")"
# THE FIXTURE THE ROWS WRITE AND THE FIXTURE THIS FILE MODELS ARE THE SAME FILE, and that is checked rather than
# assumed. 405f5288 removed one blank line from both heredocs in python_lsp_rows.sh while its subject was crashed()'s
# window: Ln 8 became a blank line, PY2, PY2N and PY3 asked for Ln 8 Col 5 on every run after it and reported
# PRECONDITION without measuring anything, PY5 asked for Ln 11 and would have written a FAIL that read as the app's,
# and this file went on passing because its own SRC_SHORT still had the blank line the script no longer wrote. The rows
# now read their line and column off the fixture, and these four cases are what keeps this file's copy honest.
FIX="$TMPD/pylsp_fixture.py"
fixture
chk "the raw fixture is the file PY4 and PY6 read back" 1 "$([ "$(cat "$FIX")" = "$(printf '%s' "$SRC")" ] && echo 1 || echo 0)"
fixture fmt
chk "the fmt fixture is the file PY6C reads back"       1 "$([ "$(cat "$FIX")" = "$(printf '%s' "$FMT_SHORT")" ] && echo 1 || echo 0)"
fixture
chk "PY2's anchor is the greet call, Ln 8 Col 5"        1 "$([ "$(fixpos 'greet("again")')" = "8 5" ] && echo 1 || echo 0)"
chk "PY2N's case-B anchor is the string, Ln 3"          1 "$([ "$(fixpos 'hi ')" = "3 13" ] && echo 1 || echo 0)"
chk "PY5's anchor is the raw line, Ln 11"               1 "$([ "$(fixpos 'x=1+2')" = "11 1" ] && echo 1 || echo 0)"
# and the format-reflow mutation has something to collapse again: on the single-blank-line fixture it was identity,
# so PY6C's control proved nothing on the build that carries it.
chk "the reflow mutation changes the fmt fixture"       1 "$([ "$(printf '%s' "$SRC_SHORT" | awk 'BEGIN{p=0} { if ($0=="" && p==1) { p=0; next } p=($0=="")?1:0; print }')" != "$SRC_SHORT" ] && echo 1 || echo 0)"
rm -rf "$TMPD"

echo
echo "checks $N, failed $BAD"
[ "$BAD" = 0 ] || exit 1
