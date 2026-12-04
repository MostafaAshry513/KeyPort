#!/usr/bin/env bash
# KeyPort completion-popup contrast frames: one popup frame per theme (selected + unselected rows) for QA
# to judge the selected-row contrast (kp-popup-contrast). Usage: popup_themes.sh app-debug.apk outdir
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ # v4.6: only the app itself (Process: PKG in FATAL EXCEPTION, ANR in PKG, native crash with Cmdline PKG); child/helper processes are logged as informational
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
helper_crashes(){ grep -E "Fatal signal|FATAL EXCEPTION" "$OUT/logcat-full.txt" | wc -l; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear
for try in 1 2 3; do
  cshift o; sleep 5; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# merged_flip_rows: the merged-head flip sign-off set (QA 2026-12-03): completion_ime_rows
# (EOF, MID, LAND, FLUSH, FLIP-ONE, NEG) PLUS the accept guards ACCEPT-ESC / ACCEPT-TAB / ACCEPT-PY-OK
# run with the popup FLIPPED (EOF, soft keyboard up), on the head with kp-completion-accept merged.
# Requires the accept-merge build: Esc/Tab verdicts are only meaningful with the guard in.
# The popup must work with the IME visible: mid-file (room below), at EOF (flips above the caret when the
# editor cannot scroll), landscape EOF, the undefined-name negative, and Enter/Esc/Tab through the flipped
# popup. Verdicts come from committed-text status; frames are the visual proof for QA.
tapt t '^ *sp.py$'; sleep 4
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; }
port() { adb shell settings put system user_rotation 0; sleep 3; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
tapup() { adb shell input tap 400 600; sleep 2; }
adot()  { adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }   # "A." (capital: class A is defined)

# ACCEPT-IME-MID: IME up, mid-file line with room below: popup appears below the caret, Enter commits a member.
tapup; IME0=$(imeup && echo yes || echo no)
goto 15; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3; shot ime-mid-before; LB=$(stlnr imb)
adb shell input keyevent 66; sleep 1.2; shot ime-mid-after; LA=$(status ima)
res ACCEPT-IME-MID "IME up ($IME0, expect yes), mid-file new line, A. -> popup below the caret (ime-mid-before.png) -> Enter commits a member (status '$LA', expect Ln $LB, Col 6)" $([ "$IME0" = yes ] && echo "$LA" | grep -q "Ln $LB, Col 6" && echo 1 || echo 0) "see ime-mid-before.png ime-mid-after.png"

# ACCEPT-IME-EOF: IME up at end of file, no scroll headroom: the popup must flip above the caret and commit.
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot ime-eof-before; LB=$(stlnr ieb)
adb shell input keyevent 66; sleep 1.2; shot ime-eof-after; LA=$(status iea)
res ACCEPT-IME-EOF "IME up, EOF new line, A. -> popup FLIPPED above the caret (ime-eof-before.png; fails before the flip fix) -> Enter commits a member (status '$LA', expect Ln $LB, Col 6)" $(echo "$LA" | grep -q "Ln $LB, Col 6" && echo 1 || echo 0) "see ime-eof-before.png ime-eof-after.png"

# ACCEPT-NEG: undefined name with IME up at EOF: no popup, Enter is a plain newline, the a. line is untouched.
adb shell input keycombination $CTRL 123; sleep 1; key enter; key a; adb shell input keyevent 56; sleep 2; shot ime-neg-before; LB=$(stlnr inb)
adb shell input keyevent 66; sleep 1.2; shot ime-neg-after; LA=$(status ina)
res ACCEPT-NEG "IME up, EOF, a. (undefined, expect NO popup in ime-neg-before.png) -> Enter: plain newline (status '$LA', expect Ln $((LB+1)), Col 1), a. line intact" $(echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see ime-neg-before.png ime-neg-after.png"

# ACCEPT-FLIP-KEYS: Enter/Esc/Tab once each through the flipped popup at EOF with the IME up.
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; key down; sleep 0.6; shot ime-flip-down; LB=$(stlnr ifd)
adb shell input keyevent 66; sleep 1.2; LD=$(status ifda)
R1=$(echo "$LD" | grep -q "Ln $LB, Col 6" && echo 1 || echo 0)
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot ime-flip-esc-before
adb shell input keyevent 111; sleep 1; SM=$(status ifem); adb shell input keyevent 66; sleep 1.2; LE=$(status ifea)
R2=$(echo "$SM" | grep -q 'Col 3' && ! echo "$SM" | grep -q 'selected' && echo "$LE" | grep -q 'Col 1' && echo 1 || echo 0)
res ACCEPT-FLIP-KEYS "flipped popup at EOF, IME up: Down+Enter commits the second member ($R1; status '$LD', expect Col 6) - Esc closes the popup, A. line untouched ($R2; mid '$SM' expect Col 3, after '$LE' expect Col 1)" $([ "$R1" = 1 ] && [ "$R2" = 1 ] && echo 1 || echo 0) "see ime-flip-down.png ime-flip-esc-before.png"

# ACCEPT-TAB-LIVE (QA): Tab on a LIVE matching flipped popup COMMITS the selected item, like Enter
# (intended: standard IDE, sora default; the guard only stops stale/non-matching lists so the key does
# its normal job - that path is ACCEPT-TAB-FLIP).
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot ime-flip-tab-before; LB=$(stlnr iftb)
adb shell input keyevent 61; sleep 1.2; shot ime-flip-tab-after; LT=$(status ifta)
res ACCEPT-TAB-LIVE "IME up, EOF, A. -> live flipped popup (ime-flip-tab-before.png) -> Tab: COMMITS the selected member (status '$LT', expect Ln $LB, Col 6, the A.mro line)" $(echo "$LT" | grep -q "Ln $LB, Col 6" && echo 1 || echo 0) "see ime-flip-tab-before.png ime-flip-tab-after.png"

# ACCEPT-FLIP-ONE: the single-item case (QA: the most common one). Narrow A. -> A.o -> A.on at EOF with the
# IME up: the popup must STAY flipped through 3 -> 1 items (the re-anchor must not un-flip a short list),
# the one row flush above the caret, and Enter commits "one".
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 2; shot ime-narrow-3
key o; sleep 2; shot ime-narrow-2
key n; sleep 2; shot ime-narrow-1; LB=$(stlnr ion)
adb shell input keyevent 66; sleep 1.2; shot ime-flip-one-after; LA=$(status ioa)
res ACCEPT-FLIP-ONE "IME up, EOF: narrow A. -> A.o -> A.on, popup stays flipped through 3 -> 1 items (ime-narrow-3/2/1.png: one row visible, flush above the caret, judged) -> Enter commits one (status '$LA', expect Ln $LB, Col 6)" $([ -n "$LB" ] && echo "$LA" | grep -q "Ln $LB, Col 6" && echo 1 || echo 0) "see ime-narrow-3.png ime-narrow-2.png ime-narrow-1.png ime-flip-one-after.png"

# ACCEPT-IME-FLUSH: the flipped window's bottom edge must sit flush above the caret row for a SHORT
# filtered list and for the LONG list (QA review: stale-height placement leaves a gap or overlap).
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; key o; key n; sleep 3; shot ime-flush-short; LB=$(stlnr ifs)
adb shell input keyevent 111; sleep 1
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot ime-flush-long
resm ACCEPT-IME-FLUSH "IME up, EOF: flipped popup bottom edge flush above the caret row with a SHORT list (A.on filter, ime-flush-short.png) and with the LONG list (A., ime-flush-long.png); a visible gap or the caret row covered = defect (judged)" 1 "see ime-flush-short.png ime-flush-long.png"

# ACCEPT-IME-EOF-LAND: landscape, IME up, EOF: popup readable above the caret, not clipped by the IME/tab strip.
land; sleep 2; adb shell input tap 800 300; sleep 2; IME1=$(imeup && echo yes || echo no)
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot ime-eof-land-before
key o; sleep 2; shot land-narrow-2
key n; sleep 2; shot land-narrow-1
adb shell input keyevent 66; sleep 1.2; shot ime-eof-land-after
port; sleep 2; LA=$(status ila)
res ACCEPT-IME-EOF-LAND "landscape, IME up ($IME1, expect yes), EOF: full list, then narrowing to 2 and 1 items -> Enter commits one (status '$LA' read after rotating back - the landscape dump with the IME up carries no status text - expect Col 6)" $([ "$IME1" = yes ] && echo "$LA" | grep -q "Col 6" && echo 1 || echo 0) "see ime-eof-land-before.png ime-eof-land-after.png (the frames are judged in ACCEPT-IME-EOF-LAND-VIS)"
# ACCEPT-IME-EOF-LAND-VIS: the frame half of ACCEPT-IME-EOF-LAND (same split as completion_ime_rows.sh).
resm ACCEPT-IME-EOF-LAND-VIS "frames ime-eof-land-before.png land-narrow-2.png land-narrow-1.png: the full list sits flush with the caret row top with >= 2 readable items, the caret row is not covered, the popup top is not above the screen (it may cover the tab strip by design), and narrowing to 2 then 1 items stays flipped and flush (judged)" 1 "ime-eof-land-before.png land-narrow-2.png land-narrow-1.png"

# saved-file proof: Ctrl+S, then count the committed member lines on the device copy (basic greps summed - ERE alternation is unreliable in toybox)
ctrl s; sleep 3
G1=$(adb shell grep -c '^A\.mro$' /sdcard/Documents/kpproj/sp.py 2>/dev/null); G2=$(adb shell grep -c '^A\.one$' /sdcard/Documents/kpproj/sp.py 2>/dev/null); G3=$(adb shell grep -c '^A\.two$' /sdcard/Documents/kpproj/sp.py 2>/dev/null)
NM=$(( ${G1:-0} + ${G2:-0} + ${G3:-0} ))
res ACCEPT-IME-FILE "saved sp.py holds the committed member lines (A.mro=$G1 A.one=$G2 A.two=$G3 total=$NM, expect 6: IME-MID + IME-EOF + FLIP-KEYS Down+Enter + FLIP-KEYS Tab-commit + FLIP-ONE + LAND)" $([ "$NM" = 6 ] && echo 1 || echo 0) "device tail: $(adb shell tail -14 /sdcard/Documents/kpproj/sp.py | tr '\n' '|')"

# ACCEPT-ESC-FLIP: the Esc accept-guard through the FLIPPED popup (EOF, IME up): Esc closes the popup,
# the A. line is untouched, caret unchanged (Col 3); Enter after is a plain newline.
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot escflip-before; LB=$(stlnr efb)
adb shell input keyevent 111; sleep 1; shot escflip-mid; SM=$(status efm)
adb shell input keyevent 66; sleep 1.2; shot escflip-after; LA=$(status efa)
res ACCEPT-ESC-FLIP "IME up, EOF, A. -> FLIPPED popup (escflip-before.png) -> Esc: popup closed, A. line untouched, caret unchanged (status '$SM', expect Ln $LB, Col 3) -> Enter: plain newline (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$SM" | grep -q "Ln $LB, Col 3" && echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see escflip-before.png escflip-mid.png escflip-after.png"

# ACCEPT-TAB-FLIP: the Tab accept-guard through the FLIPPED popup: A.zz (no member matches) -> Tab must NOT
# commit a stale/mismatched item; it inserts indent. A.zz = 4 chars, caret Col 5 before Tab.
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; key z; key z; sleep 3; shot tabflip-before; LB=$(stlnr tfb)
adb shell input keyevent 61; sleep 1.2; shot tabflip-after; LA=$(status tfa)
res ACCEPT-TAB-FLIP "IME up, EOF, A.zz -> popup empty/stale (tabflip-before.png) -> Tab: inserts indent, commits nothing (status '$LA', expect Ln $LB, Col 6-12), the A.zz line keeps its zz" $(echo "$LA" | grep -qE "Ln $LB, Col ([6-9]|1[0-2])" && echo 1 || echo 0) "see tabflip-before.png tabflip-after.png"

# ACCEPT-PY-OK-FLIP: the Enter-guard positive control through the FLIPPED popup: a fresh matching flipped
# popup must still commit on Enter. Saved-file count is cumulative: 6 from ACCEPT-IME-FILE + 1 here = 7.
adb shell input keycombination $CTRL 123; sleep 1; key enter; adot; sleep 3; shot pyokflip-before; LB=$(stlnr pfb)
adb shell input keyevent 66; sleep 1.2; shot pyokflip-after; LA=$(status pfa)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
PF1=$(adb shell grep -c '^A\.mro$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' || true); PF2=$(adb shell grep -c '^A\.one$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' || true); PF3=$(adb shell grep -c '^A\.two$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' || true); PFN=$(( ${PF1:-0} + ${PF2:-0} + ${PF3:-0} ))
res ACCEPT-PY-OK-FLIP "IME up, EOF, A. -> fresh FLIPPED popup (pyokflip-before.png) -> Enter: still commits the selected member (status '$LA', expect Ln $LB, Col 6; saved-file mro|one|two lines=$PFN, expect 7)" $(echo "$LA" | grep -q "Ln $LB, Col 6" && [ "$PFN" = 7 ] && echo 1 || echo 0) "see pyokflip-before.png pyokflip-after.png"


# ACCEPT-SIDE-BELOW (real row, QA on run 47189600960): the BELOW-caret placement with the IME DOWN
# (dumpsys-verified, mInputShown=false) and the caret on a CLEAN line in the LOWEST VISIBLE rows (7 rows
# above EOF, ~119dp below the caret: no flip, the tall list must clamp). Expectation (QA): the list
# either flips above the caret or stays INSIDE the editor - bottom edge at or above the status line,
# never over the IME or the system bar, and the top never above the editor top. Frames judged.
adb shell input keyevent 111; sleep 1
adb shell input keycombination $CTRL 123; sleep 1; key enter; key enter
for i in 1 2 3 4 5 6; do txt "# pad"; key enter; done
for i in 1 2 3 4 5 6 7; do adb shell input keyevent 19; sleep 0.3; done   # caret up 7: clean empty line, 7 rows above EOF
imeup && adb shell input keyevent 4; sleep 2                              # IME down AFTER all navigation; press BACK only when the IME is up, else BACK exits the app (run 47196096497 home-screen cascade)
IMEP0=$(imeup && echo yes || echo no)
txt "os"; adb shell input keyevent 56; sleep 3                            # tall os. list; input text does not raise the IME
IMEP1=$(imeup && echo yes || echo no)
shot side-below-port; LBP=$(stlnr sbp)
adb shell input keyevent 111; sleep 1
land; sleep 2
imeup && adb shell input keyevent 4; sleep 2
IMEL0=$(imeup && echo yes || echo no)
adb shell input keyevent 67; sleep 1; adb shell input keyevent 56; sleep 3  # retype the dot: the layout change dismissed the popup
IMEL1=$(imeup && echo yes || echo no)
shot side-below-land
adb shell input keyevent 111; sleep 1; port; sleep 2
LB=$(stlnr sbl)
res ACCEPT-SIDE-BELOW "IME down VERIFIED via dumpsys (port: pre=$IMEP0 at-shot=$IMEP1; land: pre=$IMEL0 at-shot=$IMEL1; expect all no), caret on a clean empty line in the lowest visible rows (7 rows above EOF; status port='$LBP' land-after-rotate-back='$LB', both expect non-empty - an empty read means the app was backgrounded), tall os. list BELOW the caret (side-below-port.png side-below-land.png): the list either flips above the caret or stays INSIDE the editor - bottom edge at or above the status line, never over the IME or the system bar, top never above the editor top (frames judged)" $([ "$IMEP0" = no ] && [ "$IMEP1" = no ] && [ "$IMEL0" = no ] && [ "$IMEL1" = no ] && [ -n "$LBP" ] && [ -n "$LB" ] && echo 1 || echo 0) "see side-below-port.png side-below-land.png"

# ACCEPT-SIDE-RIGHT: follow-cursor mode (landscape editor >= 500dp) with the caret near the right edge:
# the popup must stay fully on screen (the horizontal clamp is in updateCompletionWindowPosition now
# that the outside-view flag skips sora's).
land; sleep 2
adb shell input keycombination $CTRL 123; sleep 1; key enter
txt "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx=os"; adb shell input keyevent 56; sleep 3; shot side-right-land
adb shell input keyevent 111; sleep 1; port; sleep 2
resm ACCEPT-SIDE-RIGHT "landscape, caret near the right edge (long x...=os. line): the follow-cursor popup stays fully on screen, right edge visible, not cut off (side-right-land.png, judged)" 1 "see side-right-land.png"

# ACCEPT-ROTATE-POPUP: rotate with the popup open - it must be gone or sanely repositioned, never stuck.
goto 12; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3; shot rotate-popup-before
land; sleep 3; shot rotate-popup-land
port; sleep 3; shot rotate-popup-port
adb shell input keyevent 111; sleep 1
resm ACCEPT-ROTATE-POPUP "popup open mid-file, rotate portrait -> landscape (rotate-popup-land.png) -> portrait (rotate-popup-port.png): the window is GONE after each rotation (dismissed on the layout change - it used to survive at stale coordinates and cover IME keys, run 47189600960), all IME keys visible, no stuck window; re-triggers only on the next keystroke (judged)" 1 "see rotate-popup-before.png rotate-popup-land.png rotate-popup-port.png"

# ACCEPT-ROTATE-POPUP-RETRIGGER (hard): the rotate dismiss proven by what lands in the FILE, not by the status bar.
# In landscape with the IME up the dump has no status bar at all (run 47231175848: every read ''), and the popup rows
# are not in the dump either, so the old probe saw nothing even with the popup up. The file is the signal:
# with the popup showing, Enter commits and the line becomes "A.mro"; with the popup gone, Enter is a plain newline
# and the "A." line stays "A.". Count both line shapes in the saved file before and after each direction: each
# direction must add exactly one "A." and one "A.mro".
port; sleep 2
ctrl s; sleep 3                                          # flush what the earlier rows left unsaved
FA0=$(adb shell grep -c '^A\.$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r'); FM0=$(adb shell grep -c '^A\.mro$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
goto 12; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3; shot rot-rt-before
land; sleep 3; shot rot-rt-land
adb shell input keyevent 66; sleep 1.2                   # popup gone: a plain newline, the A. line must stay "A."
adot; sleep 4; shot rot-rt-retrigger                      # next keystroke must re-trigger the popup
adb shell input keyevent 66; sleep 1.2                   # commit -> A.mro
port; sleep 2; ctrl s; sleep 3
FA1=$(adb shell grep -c '^A\.$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r'); FM1=$(adb shell grep -c '^A\.mro$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
# other direction: popup up in landscape, rotate to portrait
land; sleep 2; adb shell input keyevent 66; sleep 1; adot; sleep 4; shot rot-rt-land-before
port; sleep 3; shot rot-rt-port
adb shell input keyevent 66; sleep 1.2
adot; sleep 4; shot rot-rt-port-retrigger
adb shell input keyevent 66; sleep 1.2
ctrl s; sleep 3
FA2=$(adb shell grep -c '^A\.$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r'); FM2=$(adb shell grep -c '^A\.mro$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
D1A=$((FA1-FA0)); D1M=$((FM1-FM0)); D2A=$((FA2-FA1)); D2M=$((FM2-FM1))
res ACCEPT-ROTATE-POPUP-RETRIGGER "popup open -> land: Enter is a PLAIN NEWLINE and the next keystroke re-triggers it - file deltas port->land: 'A.' +$D1A, 'A.mro' +$D1M (expect 1 and 1; a window that survived at stale coordinates commits instead, giving 'A.mroA.' and no new 'A.' line) -> popup open -> port: same two conditions, deltas 'A.' +$D2A, 'A.mro' +$D2M (expect 1 and 1); totals '$FA2' 'A.' and '$FM2' 'A.mro' lines in sp.py" $([ "$D1A" = 1 ] && [ "$D1M" = 1 ] && [ "$D2A" = 1 ] && [ "$D2M" = 1 ] && echo 1 || echo 0) "see rot-rt-before.png rot-rt-land.png rot-rt-retrigger.png rot-rt-land-before.png rot-rt-port.png rot-rt-port-retrigger.png"

# ACCEPT-ESC-TAP: Esc closes the popup and the tab strip is tappable right after (a stuck window over
# the strip would eat the tap and the status would not come back).
goto 12; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 3
adb shell input keyevent 111; sleep 1; shot esctap-closed
tapt etab '^ *(● )?sp\.py$' && TAPG=yes || TAPG=no   # the tab shows a dirty dot when earlier rows left unsaved edits (run 47189600960: tapped=no)
LA=$(status esctap)
res ACCEPT-ESC-TAP "popup open -> Esc: popup closed (esctap-closed.png) -> tap the sp.py tab strip right after (tapped=$TAPG): editor still responds (status '$LA', expect a Ln/Col read), no stuck overlay" $([ "$TAPG" = yes ] && echo "$LA" | grep -q 'Ln ' && echo 1 || echo 0) "see esctap-closed.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
