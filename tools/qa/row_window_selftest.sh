. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
. "$(dirname "$0")/lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
#!/usr/bin/env bash
# row_window_selftest.sh - prove the shared crash reader looks at a row's window, and show the defect when it does not.
#
# WHY THIS EXISTS
#   crashed() (lib/anr.inc.sh) reads only the part of logcat written while the current row ran, and the start of that
#   window is ROWLOG: the log's length when the previous row ended, closed by the emitter in lib/row_window.inc.sh. Run
#   48225957126 lost six good readings to the absence of it - one ANR at 04:59:53 marked every row after it FAIL,
#   including rows whose own evidence read "no crash, no new ANR".
#
#   Both readers are extracted from the tree rather than retyped: the shared one from lib/anr.inc.sh, and the pre-patch
#   whole-log one from a file that still carries it (those are listed in anr_reader_baseline.txt until the wide
#   migration). A window test written against a copy of the reader would pass while the reader it stands for drifted.
#
#   THE CONTROL IS THE POINT. Case 2 shows a row after the ANR is not failed when the window moved; case 4 shows the
#   pre-patch reader failing that same row on the same log; case 3 shows a writer that does not close the cursor doing
#   the same. SABOTAGE=1 takes the close away and the self-test must go red.
#
#   The rows below are written inside a heredoc body, so the row reader does not count them: they are a harness's rows,
#   not the gate's.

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

# THE SHARED READER, from the file that defines it: balanced braces from its definition to its close.
python3 - "$HERE/lib/anr.inc.sh" > "$tmp/crashed.sh" <<'PY'
import sys, re
s = open(sys.argv[1], errors="replace").read()
for name in ('anr_frame_re', 'crashed'):
    i = re.search(r'^' + name + r'\(\)\s*\{', s, re.M).start()
    d = 0
    for j in range(s.index("{", i), len(s)):
        if s[j] == "{": d += 1
        elif s[j] == "}":
            d -= 1
            if d == 0:
                print(s[i:j+1]); break
PY
[ -s "$tmp/crashed.sh" ] || { echo "row_window_selftest: could not extract anr_frame_re() and crashed() from lib/anr.inc.sh"; exit 1; }

# THE PRE-PATCH READER, CARRIED HERE RATHER THAN BORROWED FROM A LIVE SCRIPT. It used to be extracted from
# accept_rows.sh, which was the point: the defect was demonstrated on a file that shipped it. The migration removes
# those files, so the old reader is a recorded fixture now - accept_rows.sh's crashed() as it stood at f67ce1bc, the
# commit before the dominant family moved - and this self-test keeps reproducing the defect it removed.
# PAYLOAD kind=synthetic assumption="crashed() as 41 scripts defined it before the migration: the whole capture, no window, no CRASH_KIND (accept_rows.sh at f67ce1bc)"
cat > "$tmp/crashed_old.sh" <<'OLDC'
crashed_old(){ # v4.6: only the app itself (Process: PKG in FATAL EXCEPTION, ANR in PKG, native crash with Cmdline PKG); child/helper processes are logged as informational
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
helper_crashes(){ grep -E "Fatal signal|FATAL EXCEPTION" "$OUT/logcat-full.txt" | wc -l; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES. This script's evidence cell is read by the same person for the same
  # reason, and a cell naming an artifact the run never wrote is a promise about a file nothing opened. Where this
  # instrument's cells cite nothing the guard is inert; where they do, it is the whole of the rule.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
OLDC
[ -s "$tmp/crashed_old.sh" ] || { echo "row_window_selftest: the recorded pre-patch reader did not land in $tmp"; exit 1; }

# The harness. Its rows go through the real emitters; it prints what the outer script asserts on, one line per case.
cat > "$tmp/harness.sh" <<H
set -u
OUT=$OUT
PKG=$PKG
SABOTAGE=${SABOTAGE:-0}
alive() { return 0; }                       # the app is up: this case is about the log window, not the process
anr_capture_once() { :; }                   # the capture is not this file's subject
. "$tmp/crashed.sh"                          # the real reader, verbatim
. "$tmp/crashed_old.sh"                      # the reader as it was before kp-170: the whole log, no window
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
crashed "\$ROWLOG"; echo "CASE2A \$?"
resn R-WIN-2B "the row that saw the ANR" 0 "the ANR is inside this row's window" >/dev/null
crashed "\$ROWLOG"; echo "CASE2B \$?"

# CASE 4: THE PRE-PATCH READER ON THE SAME LOG. It ignores the cursor, so the ANR the row before it already saw is still
# in front of it and a row that measured nothing wrong is failed anyway. This is the defect, in code that was in the tree
# until kp-170.
printf 'earlier row\nearlier row\n' > "\$OUT/logcat-full.txt"
ROWLOG=0
resn R-WIN-4A "the row before the ANR" 0 "two lines of log behind it, no ANR yet" >/dev/null
printf '01:02:03 E ActivityManager: ANR in %s\n' "\$PKG" >> "\$OUT/logcat-full.txt"
resn R-WIN-4B "the row that saw the ANR" 0 "the ANR is inside this row's window" >/dev/null
crashed_old; echo "CASE4 \$?"

# CASE 5: THE ANR MUST BE THE FRAMEWORK'S OWN SUBJECT. A line that merely quotes the same words - another tag's record, a
# dumpsys line captured into logcat, a tool mentioning this app's ANR - is not the framework declaring this app unresponsive,
# and a reader that matches the bare string reports an ANR nobody declared.
printf 'earlier row\n' > "\$OUT/logcat-full.txt"
ROWLOG=0
printf '01:02:03 I SomeTool: recorded ANR in %s at some point\n' "\$PKG" >> "\$OUT/logcat-full.txt"
crashed "\$ROWLOG"; echo "CASE5 \$?"
printf '01:02:04 E ActivityManager: ANR in %s (app.keyport.ide/.MainActivity)\n' "\$PKG" >> "\$OUT/logcat-full.txt"
ROWLOG=1
crashed "\$ROWLOG"; echo "CASE6 \$?"

# CASE 3: the same rows written by an emitter that does not close the window (the pre-patch emitter).
old_resn() { echo "| \$1 | \$2 | MANUAL | NO-SIGNAL: \$4 |" >> "\$OUT/results.md"; }
printf 'earlier row\nearlier row\n' > "\$OUT/logcat-full.txt"
ROWLOG=0
old_resn R-OLD-1 "the row that saw the ANR" 0 "written by an emitter that does not close the window"
printf '01:02:03 E ActivityManager: ANR in %s\n' "\$PKG" >> "\$OUT/logcat-full.txt"
printf 'later row\n' >> "\$OUT/logcat-full.txt"
crashed "\$ROWLOG"; echo "CASE3 \$?"

# CASE 7: THE MONKEY ROW'S ANR BASELINE IS COUNTED IN THE ROW'S OWN WINDOW. run_f01_f22.sh counts ANRs before the monkey
# stream over the whole buffer (ANR_PRE) and counts them after the stream inside the slice that starts at its sentinel.
# Subtracting the whole-buffer number from the windowed one subtracts ANRs the row cannot see, so one earlier ANR and a
# real one during the stream cancel to zero, ANRN is not > 0, and the row writes "no crash, no new ANR" over an ANR it
# caused. The baseline line is EXTRACTED from the row, not retyped: a test written against a copy passes while the row drifts.
printf '01:02:03 E ActivityManager: ANR in %s\n01:02:04 E ActivityManager: ANR in %s\n' "\$PKG" "\$PKG" > "\$OUT/logcat-monkey-full.txt"
printf '01:02:05 E ActivityManager: ANR in %s\n' "\$PKG" > "\$OUT/logcat-monkey.txt"
ANR_PRE=1; SLICED=yes; ANR_BASE=""
eval "\$(sed -n '/^ANR_BASE=/p' $HERE/run_f01_f22.sh | head -1)"
ANR_POST=\$(grep -cE "\$(anr_frame_re)" "\$OUT/logcat-monkey.txt" || true)
echo "CASE7BASE \${ANR_BASE-unset}"
echo "CASE7 \$(( \${ANR_POST:-0} - \${ANR_BASE:-0} ))"
echo "CASE7OLD \$(( \${ANR_POST:-0} - \${ANR_PRE:-0} ))"
# THE WHOLE-BUFFER FALLBACK IS GONE, AND THIS CASE SAYS SO RATHER THAN DRIVING ARITHMETIC NOTHING REACHES. f10b1013 made a
# row with no sentinel REFUSE (WINDOW_OK=0, the verdict branch that reads it) instead of measuring the whole buffer, so the
# SLICED=no baseline above is no longer a verdict path. What has to hold now is the refusal itself: if the row ever measures
# a windowless buffer again, or the marker moves, this case goes red and names which.
echo "CASE7REFUSE \$(grep -c 'WINDOW_OK=0' $HERE/run_f01_f22.sh)"
echo "CASE7NOWINDOW \$(grep -c 'WINDOW_OK" = 0' $HERE/run_f01_f22.sh)"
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
case "$(val CASE4)" in
  0) ok "the pre-patch reader still fails the row after an ANR that was already behind the cursor - the defect, in the code kp-170 removed" ;;
  *) bad "the pre-patch reader did not reproduce the defect, so the window cases above prove nothing" ;;
esac
case "$(val CASE5)" in
  1) ok "a line that only QUOTES the ANR words is not the framework declaring this app unresponsive" ;;
  *) bad "a non-framework line mentioning 'ANR in <pkg>' was read as an ANR: the reader does not prove what it matched" ;;
esac
case "$(val CASE6)" in
  0) ok "the framework's own ANR line for this app is still seen after the tightening" ;;
  *) bad "the tightened reader no longer sees the framework's own ANR line, so it would miss every real ANR" ;;
esac
case "$(val CASE3)" in
  0) ok "an emitter that does not close the cursor leaves the next row failed by an ANR from before it - run 48225957126 in four lines" ;;
  *) bad "the control emitter did not reproduce the defect, so this test cannot tell the two shapes apart" ;;
esac
case "$(val CASE7BASE)" in
  0) ok "the monkey row's ANR baseline is 0 inside a sliced window, so its count is the window's own" ;;
  *) bad "the monkey row's ANR baseline is '$(val CASE7BASE)' for a sliced window: a whole-buffer count is subtracted from a windowed one, and the row can miss an ANR it caused" ;;
esac
case "$(val CASE7)" in
  1) ok "an ANR during the monkey stream is counted once when an earlier ANR is still in the buffer" ;;
  *) bad "an ANR during the monkey stream came out as '$(val CASE7)': the row would write 'no crash, no new ANR' over it" ;;
esac
case "$(val CASE7OLD)" in
  0) ok "the pre-fix arithmetic cancels that ANR to zero - the defect this case removes, in two lines" ;;
  *) bad "the pre-fix arithmetic gave '$(val CASE7OLD)', so this case does not reproduce the defect it claims to" ;;
esac
case "$(val CASE7REFUSE)" in
  0) bad "the row has no missing-sentinel refusal (WINDOW_OK=0): it would measure a windowless buffer again, and the fallback arithmetic CASE7 used to drive is not the only thing that came back" ;;
  *) ok "a row with no sentinel refuses instead of measuring the whole buffer - the fallback CASE7 used to drive is gone, and this case holds the refusal in its place" ;;
esac
case "$(val CASE7NOWINDOW)" in
  0) bad "the refusal marker WINDOW_OK=0 is in the row but no verdict branch reads it, so the refusal never fires" ;;
  *) ok "the verdict branch that reads WINDOW_OK is in the row, so the missing-sentinel refusal has a consumer" ;;
esac

printf 'row_window_selftest: %s\n' "$([ "$FAILED" -eq 0 ] && echo 'all cases behaved' || echo "$FAILED case(s) failed")"
[ "$FAILED" -eq 0 ]
