#!/usr/bin/env bash
# KeyPort R07 multi-caret QA rows MC0-MC7 (adb on an emulator). Usage: multicaret_rows.sh app-debug.apk outdir
#
# What this proves, and why it replaces the four weak rows in run_f01_f22.sh. Those rows assert things
# like "M > 0" and "one nodes > 0 and four nodes > 0", and every one of them passes on an editor with a
# single caret, so they cannot report the defect they exist for. Each row here names markers that must
# appear and markers that must not, and each multi-caret row is paired with a single-caret CONTROL row
# that performs the same action with one caret. A row passes only when its own result is exact; the
# control passes only when the one-caret result is exact. Together they mean a single-caret editor
# satisfies the control and fails the feature row, which is the whole point.
#
# Fixture lines are AAA / BBB / CCC / DDD rather than one / two / three / four so that no marker is a
# substring of another line: "xAAA" can never be confused with "AAA", and a count of "one" cannot be
# satisfied by "xone".
#
#   MC0  control, one caret, type x            -> xAAA only
#   MC1  Ctrl+Home, Ctrl+Alt+Down x3, type x   -> xAAA xBBB xCCC xDDD
#   MC2  one Ctrl+Z                            -> AAA BBB CCC DDD, no x
#   MC3  control, one caret, backspace at col 2 -> AZ only
#   MC4  four carets, backspace at col 2       -> AZ BZ CZ DZ, no A1Z/B2Z/C3Z/D4Z
#   MC5  Esc, then type z                      -> zAAA only
#   MC6  Ctrl+D x3 on "foo", type q            -> "q bar q baz q"
#   MC7  one Ctrl+Z after MC6                  -> "foo bar foo baz foo"
#
# The judgement lives in tools/qa/multicaret_rows.py, which has a --self-test that proves every row
# fails on a one-caret dump and passes on the many-caret one. Run that first if a row here disagrees.
APK=$1; OUT=${2:-mc-out}; PKG=app.keyport.ide
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
CTRL=113; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [tab]=61 [enter]=66 [esc]=111 [del]=67 [right]=22 [home]=122)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  return 1; }
line()  { txt "$1"; key enter; }
# The doc is four lines of distinct letters, so every marker below is unambiguous.
doc4()  { fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "AAA"; line "BBB"; line "CCC"; txt "DDD"; }
doc4b() { fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "A1Z"; line "B2Z"; line "C3Z"; txt "D4Z"; }
judge() { python3 "$HERE/multicaret_rows.py" --dump "$OUT/$1.xml" --row "$2"; }
# mres <step> <feature> <dump> <row>: PASS/FAIL from the judge, plus the app's own liveness.
mres() { local out rc; out=$(judge "$3" "$4"); rc=$?
  local r=PASS; [ $rc = 0 ] || r=FAIL
  alive || { r=FAIL; out="$out; app not running"; }
  crashed && { r=FAIL; out="$out; crash in logcat"; }
  echo "| $1 | $2 | $r | $out |" >> "$OUT/results.md"; echo "$1 $r $out"; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 0.3
  adb shell am start -n $PKG/.MainActivity >/dev/null
  local i
  for i in $(seq 1 60); do texts boot | grep -qE 'Ln [0-9]+, Col' && return 0; sleep 0.5; done; return 0; }
stline() { dump "$1" | python3 -c '
import re,sys
x=sys.stdin.read()
for m in re.finditer(r"text=\"([^\"]*)\"", x):
    t=m.group(1)
    if re.search(r"Ln \d+, Col \d+", t):
        print(t); break
'; }
python3 "$HERE/multicaret_rows.py" --self-test > "$OUT/self-test.txt" 2>&1
ST=$?; echo "self-test exit $ST (0 = every row can go red and green); see self-test.txt"

# MCPRE: the fixture is on screen and the status line is readable at all. Without this the rows below
# would each fail for the same reason and none of them would be about multi-caret.
doc4; shot mc-pre; PRE=$(stline mc-pre)
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
res MCPRE "four-line fixture is on screen and the status line reads" $([ -n "$PRE" ] && echo 1 || echo 0) "status: ${PRE:-<none>}"

# MC0/MC1: typing with one caret, then with four.
ctrl home; txt "x"; sleep 1; shot mc0; mres MC0 "one caret: typing x touches line 1 only (control for MC1)" mc0 control
doc4; ctrl home; adb shell input keycombination $CTRL $ALT ${K[down]}; adb shell input keycombination $CTRL $ALT ${K[down]}; adb shell input keycombination $CTRL $ALT ${K[down]}; sleep 1; txt "x"; sleep 1; shot mc1; mres MC1 "Ctrl+Alt+Down x3 then type x puts x at column 1 of all four lines" mc1 multi
ctrl z; sleep 1; shot mc2; mres MC2 "one Ctrl+Z undoes all four insertions and leaves the four lines whole" mc2 undo

# MC3/MC4: backspace at column 2, one caret then four. The old row asserted the lines still existed,
# which a single-caret editor satisfies by doing nothing; here each line must lose its own digit.
doc4b; ctrl home; key right; key right; key del; sleep 1; shot mc3; mres MC3 "one caret: backspace at column 2 clears line 1 only (control for MC4)" mc3 bksp_control
doc4b; ctrl home; key right; key right; adb shell input keycombination $CTRL $ALT ${K[down]}; adb shell input keycombination $CTRL $ALT ${K[down]}; adb shell input keycombination $CTRL $ALT ${K[down]}; sleep 1; key del; sleep 1; shot mc4; mres MC4 "four carets: backspace at column 2 clears the digit on every line" mc4 bksp

# MC5: Esc leaves multi-cursor, so the next keystroke edits one place.
doc4; ctrl home; adb shell input keycombination $CTRL $ALT ${K[down]}; adb shell input keycombination $CTRL $ALT ${K[down]}; adb shell input keycombination $CTRL $ALT ${K[down]}; sleep 1; key esc; sleep 1; txt "z"; sleep 1; shot mc5; mres MC5 "Esc leaves multi-cursor: typing then edits line 1 only" mc5 esc

# MC6/MC7: Ctrl+D selects the occurrences, one keystroke replaces them all, one undo restores.
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "foo bar foo baz foo"; ctrl home
ctrl d; ctrl d; ctrl d; sleep 1; txt "q"; sleep 1; shot mc6; mres MC6 "Ctrl+D x3 on foo then type q replaces all three occurrences" mc6 ctrld
ctrl z; sleep 1; shot mc7; mres MC7 "one Ctrl+Z after the Ctrl+D replace restores the line" mc7 ctrld_undo

echo "results in $OUT/results.md; failures: $(grep -c '| FAIL |' "$OUT/results.md")"
