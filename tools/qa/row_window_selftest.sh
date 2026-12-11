#!/usr/bin/env bash
# row_window_selftest.sh - prove the emitter closes the ledger's window, and show the defect when it does not.
#
# WHY THIS EXISTS
#   crashed() reads only the part of logcat written while the current row ran, and the start of that window is ROWLOG:
#   the log's length when the previous row ended. Run 48225957126 lost six good readings to the absence of it - one ANR
#   at 04:59:53 marked every row after it FAIL, including rows whose own evidence read "no crash, no new ANR".
#
#   The fix is that the emitter closes the window itself, so a script cannot write a row and leave the next one looking at
#   the whole log. That property is what this file tests, with the run's real crashed() moved in verbatim rather than a
#   stand-in: a window test written against a copy of the reader would pass while the reader it stands for drifted.
#
#   THE CONTROL IS THE POINT. Case 2 shows a row after the ANR is not failed when the emitter closed the window; case 3
#   shows the same row IS failed when the row was written by an emitter that did not - which is the pre-patch shape of
#   lib/rows.inc.sh and lib/row_cells.inc.sh, and the shape of every script that defines its own emitter today.
#
#   The rows below are written inside a heredoc body, so the row reader does not count them: they are a harness's rows,
#   not the gate's, and the ids are chosen so nobody can mistake one for a gate row.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
FAILED=0
ok()  { printf '  ok   %s\n' "$1"; }
bad() { printf '  FAIL %s\n' "$1"; FAILED=$((FAILED + 1)); }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/out"
export OUT="$tmp/out"
PKG=app.keyport.ide

# The run's real crashed(), extracted rather than retyped: balanced braces from its definition to its close.
python3 - "$HERE/run_f01_f22.sh" > "$tmp/crashed.sh" <<'PY'
import sys
s = open(sys.argv[1], errors="replace").read()
i = s.index("crashed(){")
d = 0
for j in range(s.index("{", i), len(s)):
    if s[j] == "{": d += 1
    elif s[j] == "}":
        d -= 1
        if d == 0:
            print(s[i:j+1]); break
PY
[ -s "$tmp/crashed.sh" ] || { echo "row_window_selftest: could not extract crashed() from run_f01_f22.sh"; exit 1; }

# The harness. Its rows go through the real emitters; it prints what the outer script asserts on, one line per case.
cat > "$tmp/harness.sh" <<H
set -u
OUT=$OUT
PKG=$PKG
SABOTAGE=${SABOTAGE:-0}
alive() { return 0; }                       # the app is up: this case is about the log window, not the process
anr_capture_once() { :; }                   # the capture is not this file's subject
. "$tmp/crashed.sh"                          # the real reader, verbatim
. "$HERE/lib/rows.inc.sh"                    # resn + row_window_close
# SABOTAGE=1 takes the close away, the way the pre-patch lib had it. The self-test must then fail: a test that passes
# with the fix removed is not testing the fix.
[ "\$SABOTAGE" = 1 ] && row_window_close() { :; }

# CASE 1: the emitter closes the window at the log's length, so the next row starts after it.
printf 'line one\nline two\nline three\nline four\nline five\n' > "\$OUT/logcat-full.txt"
ROWLOG=0
resn R-WIN-1 "the emitter closes the ledger's window" 0 "a row written with a five-line log behind it" >/dev/null
echo "CASE1 \${ROWLOG:-unset}"

# CASE 2: the window is real in both directions - an ANR written after the cursor is seen, and once the row that saw it
# has emitted, the same ANR is behind the cursor and the next row is not failed by it.
printf 'earlier row\nearlier row\n' > "\$OUT/logcat-full.txt"
ROWLOG=0
resn R-WIN-2A "the row before the ANR" 0 "two lines of log behind it, no ANR yet" >/dev/null
printf '01:02:03 E ActivityManager: ANR in %s\n' "\$PKG" >> "\$OUT/logcat-full.txt"
crashed; echo "CASE2A \$?"
resn R-WIN-2B "the row that saw the ANR" 0 "the ANR is inside this row's window" >/dev/null
crashed; echo "CASE2B \$?"

# CASE 3: THE CONTROL - the same rows written by an emitter that does not close the window (the pre-patch shape).
old_resn() { echo "| \$1 | \$2 | MANUAL | NO-SIGNAL: \$4 |" >> "\$OUT/results.md"; }
printf 'earlier row\nearlier row\n' > "\$OUT/logcat-full.txt"
ROWLOG=0
old_resn R-OLD-1 "the row that saw the ANR" 0 "written by an emitter that does not close the window"
printf '01:02:03 E ActivityManager: ANR in %s\n' "\$PKG" >> "\$OUT/logcat-full.txt"
printf 'later row\n' >> "\$OUT/logcat-full.txt"
crashed; echo "CASE3 \$?"
H

bash "$tmp/harness.sh" > "$tmp/result.txt" 2>&1 || { cat "$tmp/result.txt"; echo "row_window_selftest: the harness itself failed to run"; exit 1; }
val() { awk -v k="$1" '$1 == k { print $2; exit }' "$tmp/result.txt"; }

case "$(val CASE1)" in
  5) ok "the emitter closed the window at 5, the log's own length" ;;
  *) bad "after the row ROWLOG is '$(val CASE1)', not the log's 5 lines - the next row would read the whole log" ;;
esac
case "$(val CASE2A)" in
  0) ok "an ANR written after the cursor is seen by the row that follows it: the reader is looking at the window" ;;
  *) bad "crashed() did not see an ANR inside the window it was given: this test cannot tell the two shapes apart" ;;
esac
case "$(val CASE2B)" in
  1) ok "the row written after the ANR is not failed by it: the window moved past the row that saw it" ;;
  *) bad "a row after the ANR is still failed by it: the window did not move past the row that saw it" ;;
esac
case "$(val CASE3)" in
  0) ok "the control: an emitter that does not close the window leaves the next row failed by an ANR from before it - that is run 48225957126" ;;
  *) bad "the control did not reproduce the defect, so this test cannot tell the two shapes apart" ;;
esac

printf 'row_window_selftest: %s\n' "$([ "$FAILED" -eq 0 ] && echo 'all cases behaved' || echo "$FAILED case(s) failed")"
[ "$FAILED" -eq 0 ]
