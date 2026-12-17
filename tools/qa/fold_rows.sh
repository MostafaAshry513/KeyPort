#!/usr/bin/env bash
# KeyPort code-folding QA rows FOLD1-FOLD12 (phase 30b feature; written before the feature, tune after first run) (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
# v5.0: fixed sleeps replaced with adaptive polling (input helpers send keys with no sleep; every read
# waits for the condition it asserts). A row now costs the time the app actually needs, not a guess.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
stamp_provenance || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
# THE LIBRARY CALLS adb AND sleep BY NAME, and this driver's closure has to resolve them or lib_closure_check reds the push.
# A pass-through is not a stub: `command adb` is the same binary this file already calls on every line above, so nothing
# about the run changes - the names just resolve inside the driver instead of falling through to PATH from a lib.
# READY_PATTERN IS THIS FILE'S OWN READINESS TEST, not the library's wider one: every row here starts from `fresh clear`, and
# a cleared app sits on Welcome, so the library's `Ln [0-9]+, Col|Welcome` would call that screen ready where this file's
# copy kept waiting for the status line. The conversion keeps the member's behaviour; it does not inherit the library's.
adb()   { command adb "$@"; }
sleep() { command sleep "$@"; }
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl\+Shift\+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5 (from kp-qa-work): on phone widths a file opened from the tree closes the floating tree by itself, so
# Ctrl+B is a plain toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature evidence : NO-SIGNAL. The row's subject was not in this run, so it measured nothing:
  # never a PASS, never a verdict on the feature. Its status is the word NO-SIGNAL so control_assert cannot count
  # it, and its text says what was not measured. This script needs its own copy: it sources no helper file, and the
  # fixture fallback below calls resn - commit 0481dfe shipped that fallback calling an undefined command, so the
  # fallback wrote no row at all (rc 127 per row, no set -e, twenty shell errors and an empty ledger).
  local r=NO-SIGNAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | $3 |" >> "$OUT/results.md"; echo "$1 $r"; row_window_close
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
logwait() { local n=$(( ${2:-40} * 3 )); for i in $(seq 1 $n); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 0.3; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
fgsnap() { { adb shell dumpsys window | grep -m1 mCurrentFocus; adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; adb shell uiautomator dump /sdcard/fg.xml >/dev/null 2>&1; adb exec-out cat /sdcard/fg.xml 2>/dev/null | grep -o 'package="[^"]*"' | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out; for i in 1 2 3 4 5 6; do out=$(fgsnap); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
# v5.0: tapt retries the dump until the node exists (each dump is a ~1s adb round trip, so the loop self-paces),
# instead of the caller sleeping a fixed guess before a single-shot tap.
tapt() { local xy i w; for i in $(seq 1 20); do xy=$(tap_text "$1" "$2")
    # a "Files isn't responding" dialog sits on top of the picker on a slow runner: the target node is still in the dump, but a tap goes to the dialog's scrim and the chain stalls for minutes (shard D, run 47161032593: 6 min per failed chain). Press Wait, then retry.
    if grep -q "isn't responding\|has stopped" "$OUT/$1.xml" 2>/dev/null; then w=$(tap_text "$1w" '^Wait$') && adb shell input tap $w; sleep 1; continue; fi
    [ -n "$xy" ] && { adb shell input tap $xy; return 0; }; sleep 0.3; done; return 1; }
# v5.0: adaptive state waits
ST()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
LN()      { ST | sed -E 's/Ln ([0-9]+),.*/\1/'; }
waitln()  { # echo the status line number, waiting up to ${2:-8}s for it to become $1; returns 1 on timeout
  local want=$1 n=$(( ${2:-8} * 2 )) i v; for i in $(seq 1 $n); do v=$(LN); [ "$v" = "$want" ] && { echo "$v"; return 0; }; sleep 0.5; done; echo "$v"; return 1; }
waitst()  { # echo the status, waiting up to ${2:-8}s for it to differ from $1 (a reaction to input)
  local before=$1 n=$(( ${2:-8} * 2 )) i v; for i in $(seq 1 $n); do v=$(ST); [ -n "$v" ] && [ "$v" != "$before" ] && { echo "$v"; return 0; }; sleep 0.5; done; echo "$v"; return 1; }
stableln(){ # echo the line number once two consecutive reads agree (paste/undo settling)
  local i v prev; for i in 1 2 3 4 5 6 7 8; do v=$(LN); [ -n "$v" ] && [ "$v" = "$prev" ] && { echo "$v"; return 0; }; prev=$v; sleep 0.5; done; echo "$v"; return 1; }
foldc()   { grep -ac 'fold-changed' "$OUT/logcat-full.txt" 2>/dev/null || echo 0; }
waitfold(){ # wait for one more fold-changed log line than $1
  local c=$1 i; for i in $(seq 1 24); do [ "$(foldc)" -gt "$c" ] && return 0; sleep 0.3; done; return 1; }
anrwait() { # dismiss an ANR dialog by its Wait button ONLY (never Close app/OK - that kills the run, sharding-gate shard A)
  local xy; texts anrd >/dev/null; grep -q "isn't responding\|has stopped" "$OUT/anrd.xml" || return 1
  xy=$(tap_text anrw '^Wait$') && adb shell input tap $xy; sleep 1; return 0; }
refocus() { anrwait && { adb shell input tap 540 900; sleep 0.3; }; return 0; }   # tap only after a dialog was dismissed: a blind tap in landscape (FOLD8) hit the Settings rail and opened settings.json, which then stole FOLD10 (sharding gate 47153594924)
waitnode(){ # wait until dump $1 has a node matching $2 (ERE on text/content-desc)
  local i; for i in $(seq 1 20); do tap_text "$1" "$2" >/dev/null && return 0; sleep 0.3; done; return 1; }
# THE COLD START IS THE LIBRARY'S, WITH THE THREE THINGS THIS FILE HAD. All are options on lib/ready.inc.sh now:
# READY_FG makes the wait require the app in the foreground (the launcher's ANR dialog can cover a screen whose status line
# is still in the dump, and a row that types into that types into the dialog), and READY_ANR_RETRY gives a second window
# after a dialog that was seen and dismissed - this file's boot2 retry. READY_PATTERN keeps this file's readiness test, the
# status line, instead of the library's wider `Ln ...|Welcome`: every row here starts from `fresh clear` and a cleared app
# sits on Welcome, so the wider predicate would call the cleared screen ready and the rows would type into it. Its own
# fgsnap/fg_wait stay because other legs in this file call fg_wait directly.
READY_FG="$PKG"
READY_ANR_RETRY=1
READY_PATTERN='Ln [0-9]+, Col'
. "$(dirname "$0")/lib/ready.inc.sh"

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 0
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
# THE LAUNCHER'S ANR DIALOG CANNOT STEAL THE FOREGROUND. pty_rows.sh:55-58 sets this for the same dialog on this image
# (run 47862863201: "Pixel Launcher isn't responding" over the app). Run 47955002109 is why one dismissal is not
# enough: logcat has ANR in com.google.android.apps.nexuslauncher at 00:37:19.844 and the ANR window opening and being
# disposed four times through the whole open window, while anrwait's own dump showed app.keyport.ide and every picker
# dump after it showed the dialog again. Suppressed as setup; a real app ANR is still caught, because crashed() reads
# "ANR in $PKG" from logcat and never looks for the dialog.
HED=""
# The suppression itself lives in lib/anr.inc.sh, one copy for every script: a setting nobody reads back is a setting
# nobody has, and three copies of the read-back is how the pacing bug happened. This keeps the name the rows call.
hed_ensure() { # read it, set it if it is not there, read it again, and say whether a dialog was on screen
  local ok=0
  anr_suppress "$OUT" refocus || ok=1
  HED=$(adb shell settings get global hide_error_dialogs 2>/dev/null | tr -d '\r')
  [ "$ok" = 0 ] && [ "$HED" = 1 ]
}
hed_ensure || true
echo "hide_error_dialogs reads '${HED:-unset}' after setup (expect 1; pty_rows.sh:55-58 uses the same setting for this dialog)" >> "$OUT/results.md"
adb shell am start -n $PKG/.MainActivity >/dev/null
# v5.0: poll for the first editor frame instead of sleep 20; ANR dialogs are tapped as they appear
for i in $(seq 1 60); do texts warmup | grep -qE 'Ln [0-9]+, Col' && break; xy=$(tap_text anr0 '^Wait$') && adb shell input tap $xy; sleep 0.5; done
adb shell input keyevent 3; sleep 1

# helpers (keycodes: [ 71, ] 72, Home 122, End 123, Tab 61, Esc 111)
foldk()   { local c=$(foldc); adb shell input keycombination $CTRL $SHIFT 71; waitfold $c; }       # Ctrl+Shift+[
unfoldk() { local c=$(foldc); adb shell input keycombination $CTRL $SHIFT 72; waitfold $c; }       # Ctrl+Shift+]
goto()    { # retry the whole chain: a dialog that opens late eats the typed digits and the caret never moves (run 166)
  local n="$1" i
  for i in 1 2 3; do ctrl g; txt "$n"; key enter; [ "$(waitln "$n" 5)" = "$n" ] && return 0; key esc; refocus; done
  return 1; }
pasteln() { # paste the clipboard into the current tab and echo the settled line count; retries an empty paste
  local L i
  for i in 1 2 3; do ctrl v; sleep 0.5; adb shell input keycombination $CTRL 123; L=$(stableln); [ -n "$L" ] && [ "$L" != 1 ] && break; done
  echo "$L"; }
unfoldall() { cshift p; sleep 0.5; txt "Fold: Unfold All"; waitnode pal 'Unfold All'; key enter; }
palcmd()  { cshift p; sleep 0.5; txt "$1"; waitnode pal "$1"; key enter; }
homek()   { adb shell input keyevent 122; }
# the find bar keeps its last text and typing appends to it (run 30e: field showed "b = 2zz_hiddenitem"): clear it with Backspace before typing
clrfind() { adb shell input keyevent $(printf "67 %.0s" $(seq 1 40)); }
endk()    { adb shell input keyevent 123; }
# sharding: SHARD_ROWS lists the block tags this run executes (empty = every block, the serial default)
want() { [ -z "${SHARD_ROWS:-}" ] && return 0; case " $SHARD_ROWS " in *" $1 "*) return 0;; *) return 1;; esac; }
# THE ONE OPEN. Every site that needs fold.py open calls this, so a fourth site cannot be written unpaced - which is
# how the FOLD12 block came to exist: it ran `fresh clear`, which revokes MANAGE_EXTERNAL_STORAGE, and then an unpaced
# chain with no re-grant, so the app went to the Settings all-files page and the seven rows after it lost their tab.
# The chain itself is accept_rows.sh:304-309 verbatim (see the note at the fixture open below). $1 is the dump prefix.
open_fixture() {
  local p=$1 try k
  adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
  adb shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
  AFG=$(adb shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')
  hed_ensure || echo "hide_error_dialogs did not hold before the open chain (reads '${HED:-unset}')" >> "$OUT/results.md"
  texts "$p-pre" >/dev/null 2>&1
  if grep -q 'package="com.android.settings"' "$OUT/$p-pre.xml" 2>/dev/null; then adb shell input keyevent 4; sleep 2; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; fi
  for try in 1 2 3; do
    cshift o; sleep 12; for k in 1 2 3; do tapt "$p-anrw" '^Wait$' || break; sleep 4; done; tapt "$p-a" '^Documents$'; sleep 2; tapt "$p-b" '^kpproj$'; sleep 2; tapt "$p-c" 'USE THIS FOLDER|Use this folder'; sleep 2; tapt "$p-d" '^ALLOW$|^Allow$'; sleep 5
    texts "$p-chk" >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/$p-chk.xml" && grep -q 'kpproj' "$OUT/$p-chk.xml" && break
  done
  tapt "$p-t" '^ *fold.py$'; sleep 3
  # READY OR NOT MEASURED, on accept_rows.sh:318-322's shape: the app in front, a status bar, and the tab under its
  # own name. The first version of this line asked for 'Python Ln n, Col m' and the app renders 'Python   Ln 1, Col 1',
  # so a correct open reported itself as a failure and FOLD1 came back NO-SIGNAL with the editor in front (run
  # 47959883509). It uses this script's own status() pattern now, not one invented here.
  texts "$p-fg" > "$OUT/$p-fg.txt" 2>/dev/null
  FIXFG=$(grep -o 'package="[^"]*"' "$OUT/$p-fg.xml" 2>/dev/null | sort -u | tr '\n' ' ')
  FIXST=$(grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' "$OUT/$p-fg.txt" 2>/dev/null | head -1)
  FIXTAB=$(grep -c '^fold\.py$' "$OUT/$p-fg.txt" 2>/dev/null)
  case "$FIXFG" in *app.keyport.ide*) ;; *) return 1;; esac
  [ -n "$FIXST" ] && [ "${FIXTAB:-0}" -ge 1 ]
}

# fixture: method one is lines 4-7, method two lines 9-11; "item" occurs on 5, 10 and 14; "zz_hidden" only on 10
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3  # zz_hidden\n        return item\n\ndef tail():\n    return item\n' > /tmp/fold.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/fold.py /sdcard/Documents/kpproj/fold.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fold.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear
# THE ALL-FILES GRANT, READ BACK, BEFORE THE OPEN CHAIN. `fresh clear` above revokes MANAGE_EXTERNAL_STORAGE, and
# without it the app sends the open to Settings' "All files access" page instead of the picker. Run 47915500875 is
# what that costs: every shard's 200-fixture.png was the Welcome tab with `fixture status: Ln 1, Col 1`, and nineteen
# FOLD rows redded reading that tab's status line - one fact, not nineteen. Same grant accept_rows.sh and
# r03_tab_rows.sh:197 use.
#
# CONTROL LEG: KP_FIX_OPEN=0 skips the grant and the whole open chain, the way 47915500875 was broken, so the
# fallback below has to speak for every FOLD row. It is the only way to watch that fallback work: on a run where
# fold.py opens, FIXOK is 1 and resn is never called. A control run must come back with every FOLD row NO-SIGNAL,
# zero FAIL and zero missing rows. Never dispatched for a gate run - qa-split.yml's fix_open input is the only way in.
FIXOK=0; FIXFG=""; FIXCTL=0
if [ "${KP_FIX_OPEN:-1}" = 0 ]; then
FIXCTL=1; AFG=0
echo "CONTROL: KP_FIX_OPEN=0 - all-files grant and open chain skipped on purpose; this run measures the NO-SIGNAL fallback, not folding" >> "$OUT/results.md"
else
# THE FIXTURE IS PYTHON, so the status bar is the honest test that fold.py is the open tab: it reads "Python Ln n,
# Col m". A Welcome tab answers "Plain text Ln 1, Col 1", which is exactly what every row read in 47915500875.
# THE OPEN CHAIN IS accept_rows.sh's PY OPEN, VERBATIM (accept_rows.sh:304-309). That block opened sp.py on a
# device and the rows after it read the status bar and the saved file, which is a row-level PASS on the picker path.
# This script ran the same chain without its waits and its ANR dismissal and never reached fold.py once (47929790962
# in all four shards, 47947366962 in the serial job). Nothing below is tidied, shortened or re-ordered: the 12-second
# wait after the chord, the three anrwait tries, the sleeps between picker taps and the break on the dump are the
# whole point, and a targeted rows=FOLD1 run is only interpretable while this block is identical to the one that
# worked. Do not improve it on the way in.
open_fixture fix && FIXOK=1
want_close   # hide the tree so gutter/marker taps have fixed coordinates
shot "200-fixture"
[ "$FIXOK" = 1 ] || echo "fixture open did not reach fold.py (foreground ${FIXFG:-no dump}; status '$(ST)'; fold.py tab ${FIXTAB:-0}; hide_error_dialogs '${HED:-unset}')" >> "$OUT/results.md"
fi
S0=$(ST)
FIXWHY="not measured: fold.py was never the open tab, so no fold key could reach it (foreground packages: ${FIXFG:-no dump}; status bar: '${S0:-empty}'; all-files grant reads ${AFG:-0}, expect 1). This row says nothing about folding in either direction"
# A row that could not see its subject says so by name, and is not counted as a pass or as a product red: a FAIL has
# to mean the fold was measured and wrong.
if [ "$FIXCTL" = 1 ]; then
FIXWHY="CONTROL: the open chain was skipped on purpose (KP_FIX_OPEN=0), so fold.py was never opened and no fold key could reach it. This row says nothing about folding in either direction"
fi
if [ "$FIXOK" != 1 ]; then
  res() { resn "$1" "$2" "$FIXWHY"; }
fi
echo "fixture status: $S0 (fold.py open: $FIXOK)" >> "$OUT/results.md"
if want FOLD0 || want FOLD4; then
# baseline line count of the fixture via paste into a new tab (used by FOLD4)
adb shell input keycombination $CTRL 29; sleep 0.3; ctrl c; sleep 0.3; ctrl n; sleep 0.5; NL0=$(pasteln); shot 201-baseline-paste; ctrl w; sleep 0.5; ctrl w; sleep 0.3
want FOLD0 && res FOLD0 "fixture opens and paste baseline works (lines after Ctrl+End: $NL0)" $([ -n "$NL0" ] && echo 1 || echo 0) "see 201-baseline-paste.png; if 0 the tab handling (Ctrl+W on a dirty tab asks twice) needs tuning"
open_fixture ro1; want_close
fi

if want FOLD1; then
# 1 caret above a folded method: Down skips the block
unfoldall; goto 4; foldk; goto 3; key down; key down; N=$(waitln 8); shot 210-fold1
res FOLD1 "Down from above never enters the folded block (line 3 -> down x2 expects Ln 8, got Ln $N)" $([ "$N" = 8 ] && echo 1 || echo 0) "see 210-fold1.png"
fi
if want FOLD2; then
# 2 caret inside block, then fold: caret goes to fold start
unfoldall; goto 6; foldk; N=$(waitln 4); shot 211-fold2
res FOLD2 "caret inside block + fold moves caret to fold start (expects Ln 4, got Ln $N)" $([ "$N" = 4 ] && echo 1 || echo 0) "see 211-fold2.png"
fi
if want FOLD3; then
# 3 typing at the end of the start line keeps the fold; replace-all inside hidden text opens it
unfoldall; goto 4; foldk; endk; B3=$(ST); txt "#"; waitst "$B3" >/dev/null; key esc; key esc; goto 3; key down; key down; N=$(waitln 8); shot 212-fold3a
res FOLD3-TYPE "type at end of fold start line keeps the fold (goto 3, Down x2 expects Ln 8, got Ln $N)" $([ "$N" = 8 ] && echo 1 || echo 0) "see 212-fold3a.png"
ctrl h; sleep 0.5; txt "b = 2"; key tab; txt "b = 9"; adb shell input keycombination $CTRL 66; sleep 1; key esc; sleep 0.3; goto 4; key down; N=$(waitln 5); shot 213-fold3b
res FOLD3-REPLACE "Replace-all inside hidden text opens the fold (Down from line 4 expects Ln 5, got Ln $N)" $([ "$N" = 5 ] && echo 1 || echo 0) "see 213-fold3b.png"
fi
if want FOLD4; then
# 4 select-all + copy includes hidden lines
unfoldall; goto 4; foldk; adb shell input keycombination $CTRL 29; sleep 0.3; ctrl c; sleep 0.3; ctrl n; sleep 0.5; N=$(pasteln); shot 214-fold4
res FOLD4 "select-all + copy with a fold copies hidden lines (last Ln $N, baseline $NL0, the typed # adds no line)" $([ -n "$N" ] && [ "$N" = "$NL0" ] && echo 1 || echo 0) "see 214-fold4.png"
ctrl w; sleep 0.5; ctrl w; sleep 0.3; open_fixture ro2; want_close
fi
if want FOLD5; then
# 5 search a word only in hidden text
unfoldall; goto 9; foldk; adb shell input keyevent 122; adb shell input keycombination $CTRL 122
ctrl f; sleep 0.5; clrfind; txt "zz_hidden"; waitnode f5 '[0-9]+ */ *[0-9]+'; shot 215a-fold5-find; key enter; N=$(waitln 10); shot 215b-fold5-enter; texts s215 >/dev/null; key esc; shot 215-fold5
res FOLD5 "search for text that is only hidden (unique word zz_hidden on line 10 inside fold 9-11) opens the fold (status expects Ln 10, got Ln $N)" $([ "$N" = 10 ] && echo 1 || echo 0) "see 215-fold5.png"
fi
if want FOLD6; then
# 6 go to a line inside a fold
unfoldall; goto 9; foldk; goto 10; N=$(waitln 10); shot 216-fold6
res FOLD6 "go to line 10 inside a folded block opens it (status expects Ln 10, got Ln $N)" $([ "$N" = 10 ] && echo 1 || echo 0) "see 216-fold6.png"
fi
if want FOLD7; then
# 7 word wrap on/off with a fold, scroll to the end
unfoldall; goto 4; foldk; adb shell input keycombination $CTRL 123; N=$(waitln 15); shot 217-wrap-off; alt z; adb shell input keycombination $CTRL 123; N=$(waitln 15); shot 217b-wrap-on; alt z; adb shell input keycombination $CTRL 123; N=$(waitln 15); shot 217c-wrap-off-again
res FOLD7 "wrap on/off with a fold: Ctrl+End reaches the last line (Ln $N, expects 15) and app stays alive; gap/overlap judged from 217*.png (REQUIRED screenshots)" $([ "$N" = 15 ] && echo 1 || echo 0) "217-wrap-off.png 217b-wrap-on.png 217c-wrap-off-again.png"
fi
if want FOLD8; then
# 8 rotate while folded
unfoldall; goto 4; foldk; goto 1; B8=$(ST); adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 2; shot 218-landscape; ctrl g; txt 3; key enter; sleep 0.5; key down; key down; adb shell settings put system user_rotation 0; sleep 2; N=$(waitln 8); shot 218b-portrait   # landscape hides the status line: navigate blind, read it back in portrait
adb shell settings put system user_rotation 0; adb shell settings put system accelerometer_rotation 1
res FOLD8 "rotate while folded (landscape status line not read: hidden there; status before $B8): the fold still hides the block (Down x2 from line 3 expects Ln 8, got Ln $N); line numbers and layout judged from 218*.png (REQUIRED)" $([ "$N" = 8 ] && echo 1 || echo 0) "218-landscape.png 218b-portrait.png"
fi
if want FOLD9; then
# 9 undo/redo across a fold
unfoldall; goto 3; endk; B9=$(ST); txt "zz"; waitst "$B9" >/dev/null; goto 4; foldk; ctrl z; sleep 0.5; U=$(ST); shot 219a-undo; ctrl y; sleep 0.5; R9=$(ST); shot 219b-redo
res FOLD9 "undo/redo across a fold: no crash, status sane (after undo $U, after redo $R9); fold consistency judged from 219*.png" $([ -n "$U" ] && [ -n "$R9" ] && echo 1 || echo 0) "219a-undo.png 219b-redo.png"
fi
if want FOLD10; then
# 10 multi-cursor: Ctrl+D searches visible text only. Fold hides lines 10-11 ("item" on 10 and 11); visible matches: 5, 7, 14.
unfoldall; goto 9; foldk; goto 5; adb shell input keyevent 122
adb shell input keycombination $CTRL 32; sleep 0.5; adb shell input keycombination $CTRL 32; sleep 0.5; adb shell input keycombination $CTRL 32; sleep 0.5
B10=$(ST); txt "X"; waitst "$B10" >/dev/null; shot 220-fold10
key esc; sleep 0.3; adb shell input keycombination $CTRL 29; sleep 0.3; ctrl c; sleep 0.3; ctrl n; sleep 0.5; P10=$(pasteln); echo "fold10 pasted lines: $P10" >> "$OUT/results.md"
ctrl f; sleep 0.5; clrfind; txt "item"; waitnode findc '[0-9]+ */ *[0-9]+'; key enter; sleep 0.5; shot 220b-fold10-find; texts s220 >/dev/null; FI=$(grep -o -m1 -E '[0-9]+ ?/ ?[0-9]+|[0-9]+ of [0-9]+|no matches' $OUT/s220.xml | head -1 | tr -d " "); key esc; sleep 0.3; ctrl w; sleep 0.5; ctrl w; sleep 0.3; open_fixture ro3; want_close
res FOLD10 "Ctrl+D x3 with a fold: hidden matches are skipped, no caret edits hidden text (after typing X over the carets, 'item' must still match exactly 2 times: lines 10 and 11; find shows '$FI', expects 1/2)" $([ "$FI" = "1/2" ] || [ "$FI" = "2/2" ] && echo 1 || echo 0) "220-fold10.png (carets at 5, 7, 14 only)"
fi
if want FOLD11; then
# 11 split view: folds are per pane
unfoldall; goto 4; foldk; ctrl bsl; sleep 1; ctrl 2; sleep 0.3; goto 3; key down; key down; NR=$(waitln 5); shot 221a-right-pane; ctrl 1; goto 3; key down; key down; NLf=$(waitln 8); shot 221b-left-pane
res FOLD11 "split view: folds are per pane (fold made in the left pane; right pane Down x2 from line 3 expects Ln 5 unfolded, got Ln $NR; left pane expects Ln 8 folded, got Ln $NLf)" $([ "$NR" = 5 ] && [ "$NLf" = 8 ] && echo 1 || echo 0) "221a-right-pane.png 221b-left-pane.png"
ctrl bsl; sleep 1
fi
if want FOLD12; then
# reload a pristine fixture: earlier rows typed into the document (FOLD3/FOLD10), which broke the gutter-tap rows
adb shell am force-stop com.google.android.documentsui; fresh clear
# `fresh clear` revoked the all-files grant, so the open has to be open_fixture's, which re-applies it and reads it
# back. This block used to run its own unpaced chain here with no re-grant and retry it twice more: seven rows
# (FOLD12-FOLD/-UNFOLD/-DOWN/-MARKER/-CARET, FOLD13, FOLD14) depend on the tab this re-creates.
if ! open_fixture f12; then echo "fixture reset: fold.py did not open after the clear (foreground ${FIXFG:-no dump}; status '$(ST)'; fold.py tab ${FIXTAB:-0}; hide_error_dialogs '${HED:-unset}')" >> "$OUT/results.md"; fi
want_close; shot 221z-fixture-reset
# 12 tap gutter arrow / fold marker (coordinates are provisional: device is ~1080 wide, line 1 at y~252, line pitch ~40, gutter x~15, tree hidden)
unfoldall; goto 1
# line 4 centre y from the CodeEditor view top in the accessibility tree (line pitch 48px, first line centre = top+21); fixed y values broke when the tab strip height changed
# measure the editor top only once it is stable across two dumps: a transient bar caught mid-transition
# shifts the gutter Y and puts noise in the log (run 172 measured top=294 vs the usual 359)
edtop() { dump gy >/dev/null; grep -o 'class="io.github.rosemoe.sora.widget.CodeEditor"[^>]*bounds="\[[0-9]*,[0-9]*\]' "$OUT/gy.xml" | head -1 | grep -o '\[[0-9]*,[0-9]*\]$' | tr -d '[]' | cut -d, -f2; }
ETOP=""; for i in $(seq 1 10); do T=$(edtop); [ -n "$T" ] && [ "$T" = "$ETOP" ] && break; ETOP=$T; sleep 0.5; done
ELEFT=$(grep -o 'class="io.github.rosemoe.sora.widget.CodeEditor"[^>]*bounds="\[[0-9]*,[0-9]*\]' "$OUT/gy.xml" | head -1 | grep -o '\[[0-9]*,[0-9]*\]$' | tr -d '[]' | cut -d, -f1)
# the side rail takes ~120px; fold arrows sit ~56px right of the editor's left edge (a fixed x=55 hit the rail and opened a menu)
GX=$(( ${ELEFT:-120} + 56 ))
GY4=$(( ${ETOP:-168} + 21 + 3*48 )); echo "fold12 editor top=$ETOP left=$ELEFT gutter x=$GX line4 y=$GY4" >> "$OUT/results.md"
tapfolds() { grep -a 'fold-changed' "$OUT/logcat-full.txt" | grep -a 'onTouchEvent' | wc -l; }   # fold changes made by a touch (the app logs every fold change with its origin)
T0=$(tapfolds); adb shell input tap $GX $GY4; C0=$(foldc); waitfold $C0; shot 222a-gutter-tap; T1=$(tapfolds)
res FOLD12-FOLD "tap on the gutter arrow of line 4 folds it (the app logged $((T1-T0)) touch-made fold change, expect 1; the fold is visible in 222a-gutter-tap.png)" $([ $((T1-T0)) = 1 ] && grep -a 'fold-changed folds=1 by=fold:[0-9]* < onTouchEvent' "$OUT/logcat-full.txt" | tail -1 | grep -q . && echo 1 || echo 0) "222a-gutter-tap.png"
adb shell input tap $GX $GY4; C1=$(foldc); waitfold $C1; shot 222b-gutter-tap-again; T2=$(tapfolds)
res FOLD12-UNFOLD "second gutter tap unfolds it (touch-made fold changes since the first tap: $((T2-T1)), expect 1, and the last one leaves 0 folds)" $([ $((T2-T1)) = 1 ] && grep -a 'fold-changed' "$OUT/logcat-full.txt" | grep -a 'onTouchEvent' | tail -1 | grep -q 'folds=0' && echo 1 || echo 0) "222b-gutter-tap-again.png"
# keys must keep working after a gutter tap: fold by tap, then Down x2 from line 3 skips the folded block
adb shell input tap $GX $GY4; C2=$(foldc); waitfold $C2; goto 3; G0=$(LN); key down; G1=$(LN); key down; NG=$(waitln 8); echo "fold12 steps after a tap fold: goto3=$G0 down1=$G1 down2=$NG" >> "$OUT/results.md"
res FOLD12-DOWN "after a gutter-tap fold, Down x2 from line 3 expects Ln 8, got Ln $NG (goto $G0, down1 $G1)" $([ "$NG" = 8 ] && echo 1 || echo 0) "fold12 steps line in results.md"
unfoldall; goto 4; foldk; shot 222c-folded; NM=0; for X in 660 540 780 420 300; do adb shell input tap $X $GY4; sleep 0.5; goto 3; key down; key down; NM=$(waitln 5 3); [ "$NM" = 5 ] && { echo "marker tap hit at x=$X" >> "$OUT/results.md"; break; }; done; shot 222d-marker-tap
res FOLD12-MARKER "tap on the '...' marker of the folded line 4 unfolds it (Down x2 expects Ln 5, got Ln $NM); scans x=300..780 on the folded line; hit x logged" $([ "$NM" = 5 ] && echo 1 || echo 0) "222c-folded.png 222d-marker-tap.png"

# 12b gutter-tap fold with the caret INSIDE the block: caret must move to the fold start line (no caret in a hidden line)
unfoldall; goto 6; adb shell input tap $GX $GY4; C3=$(foldc); waitfold $C3; NC=$(waitln 4); shot 222e-gutter-fold-caret-inside
res FOLD12-CARET "gutter tap folds line 4 while the caret is on line 6: caret moves to the fold start (expects Ln 4, got Ln $NC); coordinates provisional" $([ "$NC" = 4 ] && echo 1 || echo 0) "222e-gutter-fold-caret-inside.png"
fi

if want FOLD13; then
# 13 (2e3b19e) folds survive a tab switch: fold line 4, open a new tab, Ctrl+Tab back (switchBy -> rebind), Down x2 from line 3 expects Ln 8
unfoldall; goto 4; foldk; ctrl n; sleep 0.5; ctrl tab; sleep 1; goto 3; key down; key down; N13=$(waitln 8); shot 223-fold-tabswitch
res FOLD13 "fold survives a tab switch and back (Down x2 from line 3 expects Ln 8, got Ln $N13)" $([ "$N13" = 8 ] && echo 1 || echo 0) "223-fold-tabswitch.png"
ctrl tab; sleep 0.3; ctrl w; sleep 0.3
fi
if want FOLD14; then
# 14 (2e3b19e) split with a different document in the active pane: fold ranges come from that pane's own document
unfoldall; ctrl bsl; sleep 1; ctrl 1; ctrl n; ctrl 2; goto 4; foldk; goto 3; key down; key down; N14=$(waitln 8); shot 224-fold-split-otherdoc
res FOLD14 "split: right pane shows fold.py while the left tab is another file; Ctrl+Shift+[ in the right pane folds fold.py's block (Down x2 from line 3 expects Ln 8, got Ln $N14; 'No block to fold here' toast = ranges from the wrong doc)" $([ "$N14" = 8 ] && echo 1 || echo 0) "224-fold-split-otherdoc.png"
ctrl bsl; sleep 1
fi

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
