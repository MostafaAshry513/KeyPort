#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort completion-popup contrast frames: one popup frame per theme (selected + unselected rows) for QA
# to judge the selected-row contrast (kp-popup-contrast). Usage: popup_themes.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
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
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL writer this script calls at TSS-ESC-TAB and never defined
# A CALL TO A FUNCTION NOTHING DEFINES IS NOT AN ABSTENTION. This script has written its own res() and resm() since it was
# cut, and it calls resn() once - the branch that abstains when the three dumps or the log window are missing - but resn
# lives in lib/rows.inc.sh, which nothing here sourced. Bash answered "resn: command not found" (status 127) on exactly
# the path that exists to say the row measured nothing, so a run whose dumps were missing wrote no TSS-ESC-TAB row at all
# instead of writing the NO-SIGNAL row that says why. Sourced here, before this script's own res/resm, so its own writers
# still win and only the missing one is borrowed.
. "$(dirname "$0")/lib/row_evidence.inc.sh"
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
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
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
# TWO DIFFERENT SUBJECTS IN ONE ROW. If no public key was written into the app's key file, the authorization step never
# ran and the shell below was never attempted: that is this box's setup, not the product, so the row is NO-SIGNAL. If the
# key IS there and the shell does not open, the app failed at something the row names - that stays a FAIL.
if [ -z "$PUB" ]; then
  precondition_row "TSS-PRE" "ssh key authorized and shell opens" "no public key was written into the app's key file (pub key found: no), so the authorization step never ran and the SSH connect was never attempted. This is a harness fact, not a product finding"
else
res TSS-PRE "ssh key authorized and shell opens" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "pub key found: $([ -n "$PUB" ] && echo yes || echo no)"
fi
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
  # THE POPUP HALF IS READ FROM THE APP'S OWN LINES, NOT FROM A DUMP, and the reason is measured rather than assumed. The
  # popup is a non-focusable PopupWindow (EditorPopupWindow:91, showAtLocation, never setFocusable), and the further
  # question was whether a window WALK could read it where the active-window dump cannot. It cannot: CompletionA11yProbeTest
  # walks UiAutomation.getWindows() on dc796334 and the list's own label is in none of them, so the list is in no
  # accessibility window at all and a screen reader has nothing to announce. That is a product gap, not an instrument
  # limit, and the fix is a semantics mirror in the app's window with a live region naming the count and the selection -
  # until it lands, no dump and no window walk can read the list, and a row that needs to read it says NO-SIGNAL naming
  # that limit rather than reading the popup directly.
  # So a dump can only ever answer "the active-window dump did not carry the popup", and the
  # old gate (`E0 -ge 1` on an alpha node) could never pass on a build where the popup works - a red that was the
  # instrument's blindness. The gate is now the same carrier ACCEPT-POPUP-ITEMS uses: `popup-pos ... items=N` with N >= 1
  # before Esc, and a `popup-hide` line after it. The alpha-node counts stay as printed evidence, named as a dump read.
  # THE WINDOWS BELOW ARE LINE RANGES IN ONE FILE, so that file has to be there before any of them is read: with no
  # log, EL0 is 0 and every "since line 0" count reads the whole history as if it had just happened, which is a
  # verdict about the product drawn from an absent artifact. A row that cannot read its own window is NO-SIGNAL.
  [ -s "$OUT/logcat-full.txt" ] || { echo "NO-SIGNAL TSS-ESC-TAB: $OUT/logcat-full.txt is absent or empty, so no popup-pos/popup-hide window can be read"; return 1; }
  EL0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  type_foo; sleep 8; shot tsstesc-before; texts tsstesc-before >/dev/null
  EB=$(stln tsstesc-before); SM=$(status tsstesc-before); E0=$(grep -c 'text="alpha"' "$OUT/tsstesc-before.xml")
  E0L=$(tail -n +$((EL0 + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'popup-pos .*items=[1-9]')
  EL1=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  adb shell input keyevent 111; sleep 1; texts tsstesc-closed >/dev/null
  E1=$(grep -c 'text="alpha"' "$OUT/tsstesc-closed.xml"); SN=$(status tsstesc-closed)
  # THE COUNTER FORM, NOT THE BARE NAME. `popup-hide` is a prefix of `popup-hide-notshowing`, which sora writes when
  # the window was NOT showing (EditorAutoCompletion:696, its own line since the dedupe came out of hide()), and that
  # line fires on keystrokes that never had a popup up at all. Esc's evidence that it closed the popup would then be
  # satisfied by any keystroke before it, so the count reads the line that carries the hide counter.
  E1L=$(tail -n +$((EL1 + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'popup-hide n=')
  adb shell input keyevent 66; sleep 1.2; EE=$(status tsstesc-enter)
  # THE TAB CONTROL IS A LOG LINE TOO, for the same reason: a dump-based "no member up" is true of every screen, so it could
  # never fail. This one can - a member list at this position would print a popup-pos line with items >= 1.
  TL0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  TB=$(stln tsstesc-enter); key f; key o; key o; key period; key z; key z; sleep 4; shot tssttab-before; texts tssttab-before >/dev/null
  T0=$(grep -c 'text="alpha"' "$OUT/tssttab-before.xml")
  T0L=$(tail -n +$((TL0 + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'popup-pos .*items=[1-9]')
  adb shell input keyevent 61; sleep 1.2; TA=$(status tssttab-after)
  # THE ABSENCE COUNTS ARE READINGS TOO, AND AN EMPTY DUMP IS AN ABSENCE THAT WAS NEVER SEEN. This row's verdict is mostly
  # zeros - no 'alpha' after Esc, no popup-pos line before it - and every one of those zeros is what a dump that was never
  # written also says. The three dumps and the log window are checked as reads first; if any is missing the row abstains
  # instead of passing on the silence.
  ESCMISS=""
  for _x in tsstesc-before tsstesc-closed tssttab-before; do [ -s "$OUT/$_x.xml" ] || ESCMISS="${ESCMISS}${ESCMISS:+, }$_x.xml"; done
  [ -s "$OUT/logcat-full.txt" ] || ESCMISS="${ESCMISS}${ESCMISS:+, }logcat-full.txt"
  if [ -n "$ESCMISS" ]; then
    resn TSS-ESC-TAB "Esc: selection cleared ('$SB' -> '$SA', no 'selected' after); with the popup up Esc closes it, with the caret inside a member" 0 "not measured: ${ESCMISS} $(printf 'was' ) not written by this run, so the zeros this row would report (no 'alpha' after Esc, no popup-pos before it) would be the reader's silence and not the app's; tsstesc-before.png tsstesc-closed.png tssttab-before.png"
  else
  res TSS-ESC-TAB "Esc: selection cleared ('$SB' -> '$SA', no 'selected' after); with the popup up (popup-pos items>=1 lines $E0L before Esc) Esc closes it (popup-hide lines after it $E1L) with the caret unmoved ('$SM' -> '$SN') and the Enter after it a plain newline ('$EE', expect Ln $((EB+1)), Col 1); Tab: with no member up at that position (popup-pos items>=1 lines $T0L) it indents instead of accepting ('$TA', expect Ln $TB, Col 8-14); nothing committed - TSS-FILE proves the file. The alpha-node counts ($E0 before Esc, $E1 after, $T0 before Tab) are a DUMP read and are printed as evidence only: the popup is a non-focusable PopupWindow and uiautomator dump reads the active window only" $( [ "$E0L" -ge 1 ] && [ "$E1L" -ge 1 ] && [ "$SM" = "$SN" ] && echo "$EE" | grep -q "Ln $((EB+1)), Col 1" && echo "$SB" | grep -q 'selected' && ! echo "$SA" | grep -q 'selected' && [ "$T0L" -eq 0 ] && echo "$TA" | grep -qE "Ln $TB, Col ([8-9]|1[0-4])" && echo 1 || echo 0 ) "see tesb.xml tesa.xml tsstesc-before.png tsstesc-closed.png tssttab-before.png"
  fi

  adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
  FA=$(grep -c '^foo\.alpha$' /home/qa/foo.ts)
  FD=$(grep -c -E '^foo\.[[:space:]]*$' /home/qa/foo.ts)
  FZ=$(grep -c -E '^[[:space:]]*foo\.zz[[:space:]]*$' /home/qa/foo.ts)
  res TSS-FILE "saved remote foo.ts holds one foo.alpha per commit (lines=$FA, expect 2) and the guard lines as typed: the foo. the Esc closed over still bare ($FD, expect 1), the foo.zz line still holding its zz ($FZ, expect 1)" $([ "$FA" = 2 ] && [ "$FD" = 1 ] && [ "$FZ" = 1 ] && echo 1 || echo 0) "tail: $(tail -6 /home/qa/foo.ts | tr '\n' '|')"
else
  res TSS-WARMUP "skipped: no ssh or no typescript-language-server" 0 "prereq missing"
fi
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
