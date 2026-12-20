#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort completion-popup contrast frames: one popup frame per theme (selected + unselected rows) for QA
# to judge the selected-row contrast (kp-popup-contrast). Usage: popup_themes.sh app-debug.apk outdir
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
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
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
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
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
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
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# ts_settings_popup: QA gate rows for the Settings-kills-completion fix on the REMOTE TypeScript path
# (same completion window as local): foo. popup must still appear after a Settings visit with the IME restored.
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
type_foo() { adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; }

sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
if [ -n "$PUB" ]; then
  : # authorized_keys written and read back by sshkey_authorize
  palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3; logwait "KeyPort : ssh: shell open" 30; SSHOK=$?; line "exit"; sleep 2
else SSHOK=1; fi
res TSS-PRE "ssh key authorized and shell opens" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "pub key found: $([ -n "$PUB" ] && echo yes || echo no)"
sudo -u qa bash -lc 'npm config set prefix ~/.npm-global >/dev/null 2>&1; npm install -g typescript typescript-language-server' >$OUT/npm.log 2>&1 || sudo npm install -g typescript typescript-language-server >>$OUT/npm.log 2>&1
TSBIN=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/.npm-global/bin:/usr/local/bin"; command -v typescript-language-server' 2>/dev/null)
sudo -u qa bash -c 'printf "const foo = { alpha: 1, beta: \"two\" };
const bad: number = \"not a number\";
function greet(name: string): string { return \"hi \" + name; }
const n: number = greet(\"x\");
export {};\n" > /home/qa/foo.ts'
res TSS-INSTALL "typescript-language-server on the qa PATH ($TSBIN)" $([ -n "$TSBIN" ] && echo 1 || echo 0) "npm.log tail: $(tail -2 $OUT/npm.log | tr '\n' '|')"
if [ "$SSHOK" = 0 ] && [ -n "$TSBIN" ]; then
  fresh; cshift r; sleep 6; txt "foo"; sleep 1; key down; key enter; sleep 8

  # TSS-WARMUP: control - foo. popup+commit before any Settings visit
  type_foo; sleep 15; shot tss-warmup-before; LB=$(stln twb)
  adb shell input keyevent 66; sleep 1.2; shot tss-warmup-after; LA=$(status twa)
  res TSS-WARMUP "control: foo. -> wait (tss-warmup-before.png popup) -> Enter commits foo.alpha (status '$LA', expect Ln $LB, Col 10)" $(echo "$LA" | grep -q "Ln $LB, Col 10" && echo 1 || echo 0) "see tss-warmup-before.png tss-warmup-after.png"

  # ACCEPT-SETTINGS-POPUP-TS: IME up -> Settings -> Esc (keyboard must come back) -> foo. popup must appear, Enter commits
  adb shell input tap 400 600; sleep 2; IME0=$(imeup && echo yes || echo no)
  palcmd "Settings: Open Settings"; sleep 3; adb shell input keyevent 111; sleep 3; IME1=$(imeup && echo yes || echo no)
  type_foo; sleep 8; shot tss-settings-before; LB=$(stln tsb)
  adb shell input keyevent 66; sleep 1.2; shot tss-settings-after; LA=$(status tsa)
  res ACCEPT-SETTINGS-POPUP-TS "remote TS: IME up ($IME0) -> Settings -> Esc: keyboard restored ($IME1, expect yes) AND foo. popup appears (tss-settings-before.png) and Enter commits foo.alpha (status '$LA', expect Ln $LB, Col 10)" $([ "$IME0" = yes ] && [ "$IME1" = yes ] && echo "$LA" | grep -q "Ln $LB, Col 10" && echo 1 || echo 0) "see tss-settings-before.png tss-settings-after.png"

  # TSS-ESC-TAB: the Esc and Tab accept guards on the remote TS path, brought up to the ASP shape
  # (stack_restore_rows.sh ASP-ESC-GUARD / ASP-TAB-GUARD: same mechanism, different server - here the
  # members come from tsserver over ssh, there from the local grammar). Four things, all measured:
  #   (a) Esc clears a 3-char selection and does not commit it;
  #   (b) Esc with the popup up closes it - the 'alpha' item node is in the dump before and gone after -
  #       and leaves the caret exactly where typing put it, so the Enter after it is a plain newline;
  #   (c) Tab on a line whose member list is empty (control: no 'alpha' node up, so there is nothing to
  #       accept) inserts an indent, and the caret moves right by the indent only;
  #   (d) nothing was committed: TSS-FILE reads the saved file back and requires one foo.alpha per
  #       commit, the foo. line the Esc closed over still bare, and the foo.zz line still holding its zz.
  goto 1
  adb shell input keycombination $SHIFT 22; sleep 0.4; adb shell input keycombination $SHIFT 22; sleep 0.4; adb shell input keycombination $SHIFT 22; sleep 0.4
  SB=$(texts tesb | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+( \([0-9]+ selected\))?')
  adb shell input keyevent 111; sleep 1; SA=$(texts tesa | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+( \([0-9]+ selected\))?')
  type_foo; sleep 8; shot tsstesc-before; texts tsstesc-before >/dev/null
  EB=$(stln tsstesc-before); SM=$(status tsstesc-before); E0=$(grep -c 'text="alpha"' "$OUT/tsstesc-before.xml")
  adb shell input keyevent 111; sleep 1; texts tsstesc-closed >/dev/null
  E1=$(grep -c 'text="alpha"' "$OUT/tsstesc-closed.xml"); SN=$(status tsstesc-closed)
  adb shell input keyevent 66; sleep 1.2; EE=$(status tsstesc-enter)
  TB=$(stln tsstesc-enter); key f; key o; key o; key period; key z; key z; sleep 4; shot tssttab-before; texts tssttab-before >/dev/null
  T0=$(grep -c 'text="alpha"' "$OUT/tssttab-before.xml")
  adb shell input keyevent 61; sleep 1.2; TA=$(status tssttab-after)
  res TSS-ESC-TAB "Esc: selection cleared ('$SB' -> '$SA', no 'selected' after); with the popup up (alpha nodes $E0) Esc closes it ($E1) with the caret unmoved ('$SM' -> '$SN') and the Enter after it a plain newline ('$EE', expect Ln $((EB+1)), Col 1); Tab: with no member up (alpha nodes $T0) it indents instead of accepting ('$TA', expect Ln $TB, Col 8-14); nothing committed - TSS-FILE proves the file" $( [ "$E0" -ge 1 ] && [ "$E1" -eq 0 ] && [ "$SM" = "$SN" ] && echo "$EE" | grep -q "Ln $((EB+1)), Col 1" && echo "$SB" | grep -q 'selected' && ! echo "$SA" | grep -q 'selected' && [ "$T0" -eq 0 ] && echo "$TA" | grep -qE "Ln $TB, Col ([8-9]|1[0-4])" && echo 1 || echo 0 ) "see tesb.xml tesa.xml tsstesc-before.png tsstesc-closed.png tssttab-before.png"

  adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
  FA=$(grep -c '^foo\.alpha$' /home/qa/foo.ts)
  FD=$(grep -c -E '^foo\.[[:space:]]*$' /home/qa/foo.ts)
  FZ=$(grep -c -E '^[[:space:]]*foo\.zz[[:space:]]*$' /home/qa/foo.ts)
  res TSS-FILE "saved remote foo.ts holds one foo.alpha per commit (lines=$FA, expect 2) and the guard lines as typed: the foo. the Esc closed over still bare ($FD, expect 1), the foo.zz line still holding its zz ($FZ, expect 1)" $([ "$FA" = 2 ] && [ "$FD" = 1 ] && [ "$FZ" = 1 ] && echo 1 || echo 0) "tail: $(tail -6 /home/qa/foo.ts | tr '\n' '|')"
else
  res TSS-WARMUP "skipped: no ssh or no typescript-language-server" 0 "prereq missing"
fi
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
