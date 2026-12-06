#!/usr/bin/env bash
# Rows for the terminal hint line now that it reaches the accessibility tree (branch kp-term-hint).
# Usage: terminal_hint_rows.sh app-debug.apk outdir
#
# The terminal draws its hint on a canvas. Before kp-term-hint, the search result, the no-match message and
# the reconnect prompt existed only as pixels, so R05's search and reconnect bullets could not be asserted
# at all. TerminalPane now mirrors the hint into the view's contentDescription and announces changes, which
# is also what a screen reader needed: the hint was unreadable to TalkBack before this.
#
#   HINTPRE          terminal open and shell ready (precondition for everything below)
#   HINTSEARCH       three echoes of SEARCHME, Ctrl+Shift+F, the needle, Enter -> the node says
#                    "match 1 of N at line L" with N at least 3
#   HINTSEARCHNONE   a needle that is not in the scrollback -> the node says so and names the needle
#   HINTSSH          precondition: an ssh session is up (the header names the target)
#   HINTRECON-CTL    control, while connected: no reconnect prompt in the tree, so the prompt below marks a drop
#   HINTRECON        after the server side drops the session: the node carries the reconnect prompt
#
# The control rows are what make the others mean something: without HINTRECON-CTL a build that always showed
# the prompt would pass HINTRECON, and without the branch's change all four search rows find no node at all.
APK=$1; OUT=${2:-hint-out}; PKG=app.keyport.ide
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [enter]=66 [esc]=111 [grave]=68)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  return 1; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 0.3
  adb shell am start -n $PKG/.MainActivity >/dev/null
  local i; for i in $(seq 1 60); do texts boot | grep -qE 'Ln [0-9]+, Col' && return 0; sleep 0.5; done; return 0; }
appfile(){ adb shell run-as $PKG cat "files/$1" 2>/dev/null; }
judge() { python3 "$HERE/terminal_hint_rows.py" --row "$1" --dump "$2"; }
vres()  { local step="$1" feature="$2" row="$3" dmp="$4"; local out rc r
  out=$(judge "$row" "$dmp"); rc=$?
  r=PASS; [ $rc = 0 ] || r=FAIL
  alive || { r=FAIL; out="$out; app not running"; }
  crashed && { r=FAIL; out="$out; crash in logcat"; }
  echo "| $step | $feature | $r | $out |" >> "$OUT/results.md"; echo "$step $r $out"; }
res()   { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }

python3 "$HERE/terminal_hint_rows.py" --self-test > "$OUT/self-test.txt" 2>&1
echo "self-test exit $? (0 = every row separates its own result from the degenerate one); see self-test.txt"

fresh clear; ctrl j; sleep 3; txt "echo HINTREADY > hintpre"; key enter; sleep 3
appfile hintpre > "$OUT/hintpre.txt"
PRE=$(grep -c HINTREADY "$OUT/hintpre.txt")
res HINTPRE "terminal open and shell ready" $([ "$PRE" -gt 0 ] && echo 1 || echo 0) "marker: $(head -c 30 "$OUT/hintpre.txt")"

# three echoes, then search for the needle. The command lines themselves contain it too, so the node's
# count is data-dependent; the row asserts the shape and that it is at least the three echoes.
i=0; while [ $i -lt 3 ]; do txt "echo SEARCHME"; key enter; sleep 1; i=$((i+1)); done
cshift f; sleep 2; txt "SEARCHME"; key enter; sleep 3; shot hint-search; texts hint-search >/dev/null
vres HINTSEARCH "Ctrl+Shift+F puts the match result in the accessibility tree as 'match 1 of N at line L'" search_match "$OUT/hint-search.xml"

cshift f; sleep 2; txt "ZZZNOPE"; key enter; sleep 3; shot hint-none; texts hint-none >/dev/null
vres HINTSEARCHNONE "a needle that is not in the scrollback reports 'no match' and names it" search_none "$OUT/hint-none.xml"

# ssh precondition, then the control while connected, then the drop.
ctrl j; sleep 2; txt "ssh qa@10.0.2.2"; key enter; sleep 12; shot hint-ssh; texts hint-ssh >/dev/null
SSH=$(texts hint-ssh | grep -c 'qa@10.0.2.2')
res HINTSSH "ssh session is up (header names the target)" $([ "$SSH" -gt 0 ] && echo 1 || echo 0) "target nodes: $SSH"
vres HINTRECON-CTL "control: while connected there is no reconnect prompt in the tree" reconnect_control "$OUT/hint-ssh.xml"
sudo pkill -f "sshd: qa" 2>/dev/null; sleep 6; shot hint-drop; texts hint-drop >/dev/null
vres HINTRECON "after the session drops the node carries 'Press Enter to reconnect to <target>'" reconnect "$OUT/hint-drop.xml"

echo "results in $OUT/results.md; failures: $(grep -c '| FAIL |' "$OUT/results.md")"
