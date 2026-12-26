#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort TypeScript-over-SSH QA rows (the language server on the CI runner's throwaway sshd). Usage: ts_rows.sh app-debug.apk outdir
# Rows: TSPRE TS-INSTALL TS-DIAG TS-HOVER TS-COMPLETE-FAST TS-COMPLETE TS-RESTART TS-RESTART-COMPLETE.
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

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
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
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
# 1 when a DUMP carries a row of the completion popup listing a member of foo's object literal. The buffer is ONE node
# holding the whole file, so its own "alpha: 1" cannot match this: only a popup row is a short node that starts with the
# member name.
# A 0 FROM THIS IS NOT "THE PRODUCT SHOWED NOTHING", and nothing may print it as if it were. The completion popup is a
# NON-FOCUSABLE PopupWindow (EditorPopupWindow:91, shown with showAtLocation and never setFocusable - that is what lets
# you keep typing while the list is up), and `uiautomator dump` reads the ACTIVE window only, so an application-panel
# window that is never active is not in the file whatever it contains. Measured on dc796334 on 25 Dec: a dump taken 2 s
# after the dot carried no popup node while the app logged popup-show showing=true for the same moment.
# THAT IS A PROPERTY OF THE TOOL, NOT OF THE PRODUCT: the popup's rows are real TextViews in an application-panel window
# and TalkBack traverses those, which is how it reads a Spinner's dropdown. So this function answers "did the active-window
# dump carry the popup", and a row that needs to know whether the popup was up reads the app's own lines
# (lib/popup_items.inc.sh) - or, once a probe settles it, the windows list rather than the active-window dump. Nothing may
# conclude from a 0 here that the popup is unannounceable or that the product is at fault.
popup_up(){ texts "$1" >/dev/null 2>&1; grep -qE 'text="alpha[^"]{0,20}"' "$OUT/$1.xml"; }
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
# resn: a row whose subject was not in this run. MANUAL unless the app died, evidence prefixed NO-SIGNAL, so it is
# never a PASS and never a verdict on the feature. Three arguments, the arity the tree's default is checked against;
# this script's helper set stops at res/resm and nothing it sources defines resn.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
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
fresh clear
# ===== remote rows: SP10 split x git gutter, SP12 remote tab in split =====
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
sudo -u qa bash -c 'cd /home/qa && git init -q . 2>/dev/null; git config user.email qa@example.com; git config user.name qa; printf "one\ntwo\nthree\nfour\n" > tracked.txt; git add tracked.txt; git commit -qm init; printf "one\ntwo changed\nthree\nfour\nfive new\n" > tracked.txt'
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
shot sp12-key
if [ -n "$PUB" ]; then
  : # authorized_keys written and read back by sshkey_authorize
  markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3; shot sp12ssh0; texts sp12ssht >/dev/null; logwait_new "KeyPort : ssh: shell open" 30; SSHOK=$?; shot sp12ssh; sleep 1; texts sshhdr >/dev/null; HDR=$(grep -c 'qa@10.0.2.2' $OUT/sshhdr.xml); shot ssh-live-header; line "exit"; sleep 2
else SSHOK=1; fi
# TWO DIFFERENT SUBJECTS IN ONE ROW, the same split ts_settings_popup carries. No public key in the app's key file means
# the authorization step never ran and the SSH connect was never attempted - this box's setup, not the product. The key
# present and the shell not opening is the app failing at something this row names, and that stays a FAIL.
if [ -z "$PUB" ]; then
  precondition_row "TSPRE" "ssh key authorized and shell opens (prereq for SP10/SP12)" "no public key was written into the app's key file (pub key found: no), so the authorization step never ran and the SSH connect was never attempted. This is a harness fact, not a product finding"
else
res TSPRE "ssh key authorized and shell opens (prereq for SP10/SP12)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "pub key found: $([ -n "$PUB" ] && echo yes || echo no)"
fi

# ===== ts real-host rows: the TypeScript language server over SSH on the CI runner (a real Linux host, QA-accepted) =====
# Install for user qa under ~/.npm-global, which the app's ssh login PATH (RemoteLsp PATH_PREFIX) includes; fall back to a system-wide install (/usr/local/bin is on that PATH too).
sudo -u qa bash -lc 'npm config set prefix ~/.npm-global >/dev/null 2>&1; npm install -g typescript typescript-language-server' >$OUT/npm.log 2>&1 || sudo npm install -g typescript typescript-language-server >>$OUT/npm.log 2>&1
TSBIN=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/go/bin:$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.cargo/bin:/usr/local/go/bin:/usr/local/bin"; command -v typescript-language-server' 2>/dev/null)
NODEV=$(sudo -u qa bash -lc 'node --version' 2>/dev/null)
sudo -u qa bash -c 'printf "const foo = { alpha: 1, beta: \"two\" };\nconst bad: number = \"not a number\";\nfunction greet(name: string): string { return \"hi \" + name; }\nconst n: number = greet(\"x\");\nexport {};\n" > /home/qa/foo.ts'   # export {} makes it a module: no global-scope redeclare artifact, one error per line (QA)
res TS-INSTALL "runner host has node ($NODEV) and typescript-language-server on the qa login PATH ($TSBIN)" $([ -n "$TSBIN" ] && echo 1 || echo 0) "npm.log tail: $(tail -2 $OUT/npm.log | tr '\n' '|')"
if [ "$SSHOK" = 0 ] && [ -n "$TSBIN" ]; then
  fresh; cshift r; sleep 3; sleep 3; txt "foo"; sleep 1; key down; key enter; sleep 8
  # TS-DIAG: the server starts over SSH, didOpen syncs, diagnostics land in the Problems palette on the right line
  FOUND=""; for i in $(seq 1 12); do cshift m; sleep 2; texts tsp >/dev/null
    if grep -q 'E 2:' $OUT/tsp.xml; then FOUND=1; break; fi
    adb shell input keyevent 111; sleep 1; sleep 7; done
  shot ts-problems; DIAG=$(grep -o 'E 2:[0-9]*  [^"]*' $OUT/tsp.xml | head -1 | cut -c1-100)
  adb shell input keyevent 111; sleep 2; shot ts-underline
  res TS-DIAG "remote foo.ts: typescript-language-server starts over SSH with no error toast and reports the deliberate type error - Problems entry '$DIAG' (expect E 2:...) plus a squiggle on line 2 (frame ts-underline.png, judged)" $([ "$FOUND" = 1 ] && echo 1 || echo 0) "see ts-problems.png ts-underline.png"
  # TS-HOVER: Alt+H on greet shows its type
  goto 3; for i in $(seq 1 9); do adb shell input keyevent 22; sleep 0.4; done; alt h; sleep 2
  HOV=""; for i in $(seq 1 20); do texts tsh >/dev/null
    if grep -q 'Esc closes' $OUT/tsh.xml && ! grep -q 'Loading' $OUT/tsh.xml && grep -qi 'greet' $OUT/tsh.xml; then HOV=1; break; fi
    sleep 3; done
  shot ts-hover; HT=$(grep -o 'text="[^"]*(Esc closes)"' $OUT/tsh.xml | head -1 | cut -c1-120)
  res TS-HOVER "Alt+H on greet in the remote ts file: hover shows the type ($HT)" $([ "$HOV" = 1 ] && echo 1 || echo 0) "see ts-hover.png"
  adb shell input keyevent 111; sleep 1
  # TS-COMPLETE-FAST: type foo. and frame ~0.3 s later, before the 800 ms diagnostics tick. With no Ctrl+Space the only completion request is the one the dot triggered, so a popup here proves completion synced the text itself (F1 cannot hide behind the lint delay)
  # HARD (Enter probe): with the popup showing, Enter commits alpha (Col 10); with no popup it is a plain newline
  # (Col 1). The probe runs BEFORE the frame on purpose - screencap costs ~1 s, which would push Enter past the tick.
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; sleep 0.3
  adb shell input keyevent 66; sleep 1.2; shot ts-completion-fast; LA=$(status tcfa)
  # The app's own completion line (RemoteCompletion.kt:61) says what the server returned and what the filter kept, so a
  # row that offered nothing can say whether the server answered empty, answered with items the filter dropped, or was
  # never asked. Read it before the retry below, which triggers another request.
  ALOG=$(grep -o 'completion: [^|]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -c1-130)
  # A commit that did not land inside 300 ms cannot say whether the popup was empty, absent or mid-show, and the 0.3 s
  # window forbids a dump before Enter. So the position is repeated once with the popup given time and the screen read:
  # that separates this row's own window from a product that drops the commit (the same source flipped between
  # 48363730508 Col 10 and 48372199307 Col 5).
  FASTD=''
  if ! echo "$LA" | grep -q 'Col 10'; then
    adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; sleep 2
    PU2=0; popup_up tcf2pop && PU2=1
    adb shell input keyevent 66; sleep 1.2; LAD=$(status tcf2)
    FASTD="; retry with 2 s: the dump $([ "$PU2" = 1 ] && echo 'carried the popup list' || echo 'did not carry the popup, which is not a statement about the product - the completion list is in no accessibility window at all, so no dump can read it'), Enter then read '${LAD:-none}'"
  fi
  res TS-COMPLETE-FAST "foo. typed, Enter 0.3 s after the dot (before the 800 ms diagnostics tick, no Ctrl+Space retrigger): the popup was up and committed alpha (status '$LA', expect Col 10; a plain newline would read Col 1)$FASTD; app log: ${ALOG:-no completion line in logcat}" $(echo "$LA" | grep -q 'Col 10' && echo 1 || echo 0) "see ts-completion-fast.png (the line after the commit)"
  # TS-COMPLETE: same position after the lint tick, explicit Ctrl+Space
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; sleep 2
  adb shell input keycombination $CTRL 62; sleep 3; shot ts-completion
  # THE COMMIT IS THE SUBJECT, AND THE APP'S OWN LINE IS THE ITEM COUNT. A uiautomator dump costs 1-2 s and the same
  # accessibility traffic that answers it is what takes the popup down, so gating the verdict on it reported NO-SIGNAL for
  # a behaviour the row had already proven: run 48389034961's dump tcpop.xml held no list while Enter still landed at Col
  # 10, with the app logging raw=2 prefixHits=2 for that position. The status after Enter is the discriminator a plain
  # newline cannot fake (Col 1), and RemoteCompletion.kt:61 logs the item count before it publishes, so raw>0 with
  # prefixHits>0 is what the popup held there. TS-COMPLETE-FAST (above) and TS-RESTART-COMPLETE already judge the same
  # behaviour this way. The dump and the frame stay as evidence of the route, not as the gate.
  PU=0; popup_up tcpop && PU=1
  adb shell input keyevent 66; sleep 1.2; shot ts-completion-after; LB=$(status tcpa)
  BLOG=$(grep -o 'completion: [^|]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -c1-130)
  # Does the server hold the text typed in this session at all? Type a declaration that exists only in the edited
  # buffer and hover it: an answer proves the server has the typed text, so a completion that offered nothing is the
  # server's own answer (or the product not showing it); no answer proves the sync path never delivered the edit.
  # Run 48372199307 could not tell those apart: its frames show no popup at either position while the problem count kept
  # changing, and nothing in the app logs a completion's item count.
  adb shell input keyevent 111; sleep 1
  adb shell input keycombination $CTRL 123; sleep 1; key enter
  line 'const kpSyncProbe = 41;'
  sleep 3
  for i in $(seq 1 10); do adb shell input keyevent 21; sleep 0.2; done
  alt h; sleep 2
  SY=0; for i in $(seq 1 4); do texts tcsync >/dev/null
    if grep -q 'Esc closes' "$OUT/tcsync.xml" && ! grep -q 'Loading' "$OUT/tcsync.xml"; then SY=1; break; fi
    sleep 3; done
  adb shell input keyevent 111; sleep 1
  RRAW=$(printf '%s' "$BLOG" | grep -o 'raw=[0-9]*' | cut -d= -f2)
  RHIT=$(printf '%s' "$BLOG" | grep -o 'prefixHits=[0-9]*' | cut -d= -f2)
  POPR="popup: the dump $([ "$PU" = 1 ] && echo 'carried the list' || echo 'does not carry it - the completion list is in NO accessibility window at all (CompletionA11yProbeTest walks UiAutomation.getWindows() and its own label is in none of them, 25 Dec), so no dump and no window walk can read it, and this is not evidence about the product'), and ts-completion.png is the frame at that moment"
  if [ -z "$BLOG" ]; then
    resn TS-COMPLETE "fresh line, foo., past the lint tick, Ctrl+Space offers the members -> Enter commits alpha (expect Col 10; a plain newline would read Col 1)" "the app logged no completion line for this position (KeyPortLsp, RemoteCompletion.kt:61), so this row cannot say what Ctrl+Space offered; status after Enter '${LB:-none}'; $POPR; a symbol typed in this session answers hover: $([ "$SY" = 1 ] && echo yes || echo no)"
  elif [ "${RRAW:-0}" -eq 0 ] || [ "${RHIT:-0}" -eq 0 ]; then
    res TS-COMPLETE "fresh line, foo., past the lint tick, Ctrl+Space offers the members -> Enter commits alpha (expect Col 10; a plain newline would read Col 1)" 0 "the app's own line says the server offered ${RRAW:-?} item(s) and ${RHIT:-?} matched the typed 'foo.', so there was no member list for Enter to commit (status '$LB'); $POPR; app log: $BLOG"
  else
    res TS-COMPLETE "fresh line, foo., past the lint tick, Ctrl+Space offers the members -> Enter commits alpha (expect Col 10; a plain newline would read Col 1)" $(echo "$LB" | grep -q 'Col 10' && echo 1 || echo 0) "app: $BLOG; Enter then left '$LB' (a plain newline reads Col 1); $POPR; a symbol typed in this session answers hover: $([ "$SY" = 1 ] && echo yes || echo no); see ts-completion.png ts-completion-after.png"
  fi
  # TS-RESTART: pkill the server; the next hover restarts it (or errors cleanly), no hang or crash
  PIDB=$(pgrep -f typescript-language-server | sort -n | tr '\n' ','); sudo pkill -f typescript-language-server; sleep 3; PIDK=$(pgrep -f typescript-language-server | sort -n | tr '\n' ',')
  goto 3; for i in $(seq 1 9); do adb shell input keyevent 22; sleep 0.4; done; markl; alt h; sleep 2
  HOV2=""; for i in $(seq 1 25); do texts tsk >/dev/null
    if grep -q 'Esc closes' $OUT/tsk.xml && ! grep -q 'Loading' $OUT/tsk.xml; then HOV2=1; break; fi
    if grep -q 'Language server failed to start' $OUT/tsk.xml; then HOV2=2; break; fi
    sleep 3; done
  alive && A=yes || A=no; crashed "${ROWLOG:-}" && C=yes || C=no; shot ts-after-kill
  PIDA=$(pgrep -f typescript-language-server | sort -n | tr '\n' ',')
  res TS-RESTART "pkill typescript-language-server (pid before=$PIDB right-after-kill='$PIDK' after-restart=$PIDA - the kill is proven by the pid list, not a frame), then Alt+H: hover answered again after a transparent restart (state $HOV2: 1=answer, 2=clean failure text; app alive $A, crash $C), no hang (bounded 75s poll)" $([ -n "$HOV2" ] && [ -n "$PIDB" ] && [ -z "$PIDK" ] && [ -n "$PIDA" ] && [ "$PIDB" != "$PIDA" ] && [ "$A" = yes ] && [ "$C" = no ] && echo 1 || echo 0) "see ts-after-kill.png (a start-error toast would show in this frame)"
  # TS-RESTART-COMPLETE: after the restart, completion must work with no edit-wait - type a char, then foo. right away and frame; the members must come from the completion path's own sync (a restarted server has no copy of the text)
  adb shell input keyevent 111; sleep 1
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key z; adb shell input keyevent 66; key f; key o; key o; adb shell input keyevent 56; sleep 0.3
  adb shell input keyevent 66; sleep 1.2; shot ts-restart-completion; LC=$(status tcra)
  res TS-RESTART-COMPLETE "right after the server restart, a char then foo. with no waiting: Enter 0.3 s after the dot commits alpha (status '$LC', expect Col 10; a plain newline would read Col 1 - the restarted server has no copy of the text, so the completion path synced it itself)" $(echo "$LC" | grep -q 'Col 10' && echo 1 || echo 0) "see ts-restart-completion.png (the line after the commit)"
fi
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
