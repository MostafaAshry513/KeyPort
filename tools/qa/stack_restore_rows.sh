#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort ime-restore2 stack gate: Settings close restores the IME (editor and terminal), completion popup after Settings, KPINSET-IME, accept guards.
# Usage: stack_restore_rows.sh app-debug.apk outdir
# THE TOGGLE IS THE SUBJECT HERE: the Ctrl+` presses below are the subject of the IME-restore rows (one of them measures
# "on the unfixed tree this RE-OPENS the pane"), so they stay as presses and are not migrated to a state helper.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# THE DUMP IS THE SHARED HELPER, NOT A LOCAL COPY. The copy threw away uiautomator's output and its exit status and then
# read whatever was on the device, so a failed dump returned the PREVIOUS row's screen (lib/dump.inc.sh records run
# 47727565939 measuring exactly that). Run 48368408618 read status '' for six rows in a row and 0 Settings-panel nodes
# from both entry paths, which is the shape an empty or stale dump makes, and nothing here could tell that apart from a
# product that had stopped drawing.
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/count.inc.sh"   # a read that failed is not a 0: dev_count/xml_count say which file
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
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
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  dump "$1" >/dev/null 2>&1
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
# THE PANE'S OWN FOCUS STATE, FROM THE DUMP, FOR THE ROW THAT HAS TO TAP IT. tap_text only ever matches a node's text= or
# content-desc=, so a tap aimed at the terminal has to name the pane's content-desc ('KeyPort shell: ...') and there is no
# way to ask that helper whether the tap it sent actually landed on the pane. This reads the attribute the tap is supposed
# to change: requestFocus on ACTION_DOWN (TerminalPane.kt:75-82) leaves focused=true on the TerminalPane node.
pane_focus() { # $1 dump name; echoes the TerminalPane node's focused attribute, or 'absent'
  python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    if 'app.keyport.ide.TerminalPane' not in n: continue
    v=re.search(r' focused="([^"]*)"',n); print(v.group(1) if v else 'absent'); sys.exit(0)
print('absent')
PYX
}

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
# THE WELCOME TAB HAS TO GO BEFORE ANYTHING ELSE: it draws over the editor and swallows taps meant for it (the trap
# run 48288411478 hit in F20). Up to three taps of "Don't show this again"; nonzero when it will not close, and the doc
# gate below then reports it as the screen in front.
dismiss_welcome() { # $1 = dump name
  local n=0
  texts "$1" >/dev/null
  while grep -q "Don.t show this again" "$OUT/$1.xml"; do
    [ $n -ge 3 ] && return 1
    tapt "${1}_w$n" "Don.t show this again" || return 1
    sleep 2; n=$((n+1)); texts "$1" >/dev/null
  done
  return 0
}
# A FOREIGN WINDOW IN FRONT IS NOT A FIXTURE. On the multi-script arm (run 48453805820, kp-qa-wire2 a3022c9) the doc gate
# below read com.android.settings as the window in front: sp.py had never become the active tab, so six IME rows reported
# NO-SIGNAL with the same sentence and ASP-FILE read 0 of its 4 commits. Nothing here had ever cleared a window another
# script left behind, and nothing proved KeyPort was the window in front before the rows typed into it.
front_pkg() { adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | grep -o '[a-zA-Z0-9_.]*/[a-zA-Z0-9_.$]*' | cut -d/ -f1; }
front_clear() { # force-stop the window in front unless it is this app or a launcher; echoes the package it cleared
  local p; p=$(front_pkg)
  case "$p" in
    ""|"$PKG"|com.android.systemui|*launcher*) echo ""; return 0;;
  esac
  adb shell am force-stop "$p" >/dev/null 2>&1; echo "$p"
}
adb shell am force-stop com.google.android.documentsui
FOREIGN=$(front_clear); [ -n "$FOREIGN" ] && adb shell am force-stop "$FOREIGN" >/dev/null 2>&1
# THE GRANT, AFTER THE CLEAR AND BEFORE THE APP STARTS. `fresh clear` revokes MANAGE_EXTERNAL_STORAGE, and without it the
# picker is answered by the app's own "Allow access to manage all files" page - the screen run 48455612919's SP14 and run
# 48453805820's IME rows measured. The grant is put here and the app restarted so it starts with it, not after it.
fresh clear; fresh
# THE WELCOME TAB IS DISMISSED BEFORE THE FOLDER IS PICKED. Run 48368408618 never did: the overlay swallowed the
# folder-picker taps so sp.py never opened, and the first row's Ctrl+S went to the still-active Welcome tab and opened
# the system Save dialog - kis.xml, kisp.xml and tis.xml are all com.google.android.documentsui with "Welcome" in the
# filename field - which then stayed in front for the rest of the run. Nine rows measured that dialog.
dismiss_welcome s0w || true
# THE APP HAS TO BE THE WINDOW IN FRONT BEFORE A CHORD IS SENT. A chord goes to whatever holds focus, so a fixture that
# starts typing over another app's window measures that window. Two tries: prove it, and when the proof fails clear the
# window in front, restart the app and prove it again. FRONTWHY carries what happened into the control row's evidence.
FRONTWHY=""
for f in 1 2; do
  fg_wait "$PKG" >/dev/null && { FRONTWHY="KeyPort was the window in front before the folder was picked (try $f)"; break; }
  FP=$(front_pkg); FGN=$(front_clear)
  FRONTWHY="the window in front after start $f was ${FP:-unread}$([ -n "$FGN" ] && echo ", which the fixture force-stopped"), so the app was restarted"
  fresh; sleep 2; dismiss_welcome s0w || true
done
open_doc() { # the folder picker -> kpproj -> sp.py, three attempts; leaves sp.py open in the editor
  for try in 1 2 3; do
    cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
    texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
  done
  tree_pick sp.py 8; sleep 3; want_close
}
open_doc
# accept_settings_popup: ACCEPT-SETTINGS-POPUP gate for the Settings-kills-completion fix.
# After a Settings visit the completion popup must still appear AND the keyboard restore must still work.
# Asserted by an actual commit (Enter -> A.mro()/A.one() line, caret Col 7), frames as secondary evidence.
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
type_dot() { adb shell input keycombination $CTRL 123; sleep 1; key enter; adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }

# stack_restore_rows: the gate that counts for kp-ime-restore2 on the STACK (flip + ime-restore2), QA 2026-12-03.
# ASP warmup; Settings with the IME up -> Esc -> A. popup within 10 s MID-FILE and at EOF (keyboard restored);
# ASP with the IME down (stays down); KPINSET-IME before/(a)/(b)/(c) with restore-on-close ASSERTED;
# the Esc/Tab accept guards once. Commits asserted by caret Col 7; frames are QA's visual proof.
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
is_land() { adb exec-out screencap -p > /tmp/kpwh.png 2>/dev/null; file /tmp/kpwh.png | grep -oE '[0-9]+ x [0-9]+' | awk -F' x ' '{exit !($1>$2)}'; }
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 2
  for i in $(seq 1 5); do is_land && return 0; sleep 2; done
  adb emu rotate; sleep 4; is_land && return 0; adb emu rotate; sleep 5; is_land; }
port() { adb shell settings put system user_rotation 0; sleep 2
  for i in $(seq 1 5); do is_land || return 0; sleep 2; done
  adb emu rotate; sleep 4; is_land && return 1 || return 0; }
adot()  { adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }

imeup_wait() { for i in 1 2 3 4 5 6; do imeup && { echo yes; return; }; sleep 1; done; echo no; }
# resn is resm under a second name (fling_probe.sh:43): same MANUAL verdict column, evidence prefixed NO-SIGNAL. This
# script's helper set stops at res/resm, so it carries its own copy rather than borrowing a name that is not there.
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
# THE FIXTURE HAS TO PROVE sp.py IS THE DOCUMENT IN FRONT BEFORE ANY ROW TYPES INTO IT. Run 48368408618 typed into a
# screen where sp.py had never become the active tab: ASP-WARMUP read 'Ln 1, Col 1' - the one-line untitled doc a
# cleared start opens, which has no language scope so no completion can appear - and the rows after it read no status at
# all. Nine rows reported that as a feature failure. The proof is the one F20 uses (run_f01_f22.sh:332): the caret has
# to land where only the 30-line sp.py can put it, with a node naming sp.py on screen and no picker, palette or Welcome
# overlay in front, and the dump has to have been read at all.
doc_gate() { # prints nothing when sp.py is the focused document, else the screen that was in front
  local f="$OUT/docchk.xml" st pkg; st=$(status docchk)
  pkg=$(grep -o 'package="[^"]*"' "$f" 2>/dev/null | head -1 | sed 's/package="//;s/"//')
  if [ ! -s "$f" ]; then echo "the screen could not be read ($(dump_reason))"
  elif [ "$pkg" != "$PKG" ]; then echo "the screen in front is $pkg, not $PKG: a system dialog or another app covers the editor"
  elif grep -q "Don.t show this again" "$f"; then echo "the Welcome screen is still up"
  elif grep -qE 'USE THIS FOLDER|Use this folder|No folder open|Enter next|Type text' "$f"; then echo "a folder picker or the palette is in front of the editor"
  elif ! grep -q 'sp\.py' "$f"; then echo "no tab or tree node on screen names sp.py"
  elif [ -z "$st" ]; then echo "the editor status bar is absent"
  elif [ "$(stln docchk)" -le 1 ] 2>/dev/null; then echo "the caret is on line 1 ('$st'), so the document in front is not the 30-line sp.py"
  fi
}
adb shell input keycombination $CTRL 123; sleep 1; texts docchk >/dev/null   # MOVE_END: a one-line doc stays on line 1
DOCW=$(doc_gate)
# ONE RECOVERY, THEN THE ROW SAYS WHAT IT SAW. When the gate names another package in front, that window is cleared and
# the document opened again: a foreign window is the fixture's problem, not the app's. A second failure stands as it is,
# and the rows below are NO-SIGNAL with the screen named, never a verdict about the product.
DOCFIX=""
case "$DOCW" in
  *"the screen in front is "*)
    OTH=$(printf '%s' "$DOCW" | sed -n 's/.*the screen in front is \([^,]*\),.*/\1/p')
    adb shell am force-stop "$OTH" >/dev/null 2>&1
    DOCFIX="the first read found $OTH in front, so the fixture force-stopped it and opened sp.py again"
    fresh; sleep 2; dismiss_welcome s0w || true; open_doc
    adb shell input keycombination $CTRL 123; sleep 1; texts docchk >/dev/null
    DOCW=$(doc_gate)
    [ -n "$DOCW" ] && DOCW="$DOCFIX; then: $DOCW"
  ;;
esac
FGP=$(front_pkg)
# ASP-WARMUP: control - EOF popup+commit before any Settings visit
type_dot; sleep 8; shot asp-warmup-before
adb shell input keyevent 66; sleep 1.2; shot asp-warmup-after; LA=$(status awa)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
if [ -n "$DOCW" ]; then
  resn ASP-WARMUP "control: A. -> wait -> Enter commits the first member (status '$LA', expect Col 7)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; window in front when it typed: ${FGP:-unread}${FOREIGN:+, after clearing $FOREIGN}; ${FRONTWHY}; it read: see asp-warmup-before.png asp-warmup-after.png"
else
  res ASP-WARMUP "control: A. -> wait -> Enter commits the first member (status '$LA', expect Col 7)" $(echo "$LA" | grep -q 'Col 7' && echo 1 || echo 0) "the fixture's own proof: window in front ${FGP:-unread}, the caret at $(stln docchk) on the 30-line sp.py, ${FRONTWHY}${FOREIGN:+; cleared $FOREIGN}${DOCFIX:+; $DOCFIX}; see asp-warmup-before.png asp-warmup-after.png"
fi

# ACCEPT-SETTINGS-POPUP-IMEUP: keyboard UP -> Settings -> Esc: keyboard RESTORED (the ime-restore2 fix) AND
# the A. popup appears at EOF within 10 s and Enter commits (the flip keeps it alive at EOF with the IME up).
adb shell input tap 400 600; sleep 2; IME0=$(imeup && echo yes || echo no)
palcmd "Settings: Open Settings"; sleep 3; adb shell input keyevent 111; sleep 3; IME1=$(imeup && echo yes || echo no)
type_dot; sleep 8; shot asp-imeup-before
adb shell input keyevent 66; sleep 1.2; shot asp-imeup-after; LA=$(status aia)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
if [ -n "$DOCW" ]; then
  resn ACCEPT-SETTINGS-POPUP-IMEUP "IME up ($IME0) -> Settings -> Esc: keyboard restored ($IME1, expect yes) AND A. popup at EOF within 10 s, Enter commits (status '$LA', expect Col 7)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; it read: see asp-imeup-before.png asp-imeup-after.png"
else
  res ACCEPT-SETTINGS-POPUP-IMEUP "IME up ($IME0) -> Settings -> Esc: keyboard restored ($IME1, expect yes) AND A. popup at EOF within 10 s, Enter commits (status '$LA', expect Col 7)" $([ "$IME0" = yes ] && [ "$IME1" = yes ] && echo "$LA" | grep -q 'Col 7' && echo 1 || echo 0) "see asp-imeup-before.png asp-imeup-after.png"
fi

# ACCEPT-SETTINGS-POPUP-IMEUP-MID: keyboard UP -> Settings -> Esc: restored, then MID-FILE (room below):
# the A. popup appears within 10 s and Enter commits a member on the clean inserted line.
adb shell input tap 400 600; sleep 2; IME0=$(imeup && echo yes || echo no)
palcmd "Settings: Open Settings"; sleep 3; adb shell input keyevent 111; sleep 3; IME1=$(imeup && echo yes || echo no)
goto 15; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 8; shot asp-mid-before; LB=$(stlnr amb)
adb shell input keyevent 66; sleep 1.2; shot asp-mid-after; LA=$(status ama)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
if [ -n "$DOCW" ]; then
  resn ACCEPT-SETTINGS-POPUP-IMEUP-MID "IME up ($IME0) -> Settings -> Esc: restored ($IME1, expect yes) AND mid-file A. popup within 10 s (asp-mid-before.png), Enter commits on the new line (status '$LA', expect Ln $LB, Col 7)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; it read: see asp-mid-before.png asp-mid-after.png"
else
  res ACCEPT-SETTINGS-POPUP-IMEUP-MID "IME up ($IME0) -> Settings -> Esc: restored ($IME1, expect yes) AND mid-file A. popup within 10 s (asp-mid-before.png), Enter commits on the new line (status '$LA', expect Ln $LB, Col 7)" $([ "$IME0" = yes ] && [ "$IME1" = yes ] && [ -n "$LB" ] && echo "$LA" | grep -q "Ln $LB, Col 7" && echo 1 || echo 0) "see asp-mid-before.png asp-mid-after.png"
fi

# ACCEPT-SETTINGS-POPUP-IMEDOWN: keyboard DOWN -> Settings -> Esc: stays down AND the popup still appears at EOF.
adb shell input keyevent 4; sleep 2; IME0=$(imeup && echo yes || echo no)
palcmd "Settings: Open Settings"; sleep 1; IMEP=$(imeup && echo yes || echo no); sleep 2; adb shell input keyevent 111; sleep 1; IME1=$(imeup_wait)
type_dot; sleep 8; shot asp-imedown-before
adb shell input keyevent 66; sleep 1.2; shot asp-imedown-after; LA=$(status ada)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
if [ -n "$DOCW" ]; then
  resn ACCEPT-SETTINGS-POPUP-IMEDOWN "IME down ($IME0) -> Settings -> Esc: keyboard stays down ($IME1, expect no; probe while Settings is open: $IMEP, yes would mean the palette path raised it) AND A. popup appears, Enter commits (status '$LA', expect Col 7)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; it read: see asp-imedown-before.png asp-imedown-after.png"
else
  res ACCEPT-SETTINGS-POPUP-IMEDOWN "IME down ($IME0) -> Settings -> Esc: keyboard stays down ($IME1, expect no; probe while Settings is open: $IMEP, yes would mean the palette path raised it) AND A. popup appears, Enter commits (status '$LA', expect Col 7)" $([ "$IME0" = no ] && [ "$IME1" = no ] && echo "$LA" | grep -q 'Col 7' && echo 1 || echo 0) "see asp-imedown-before.png asp-imedown-after.png"
fi

# KPINSET-IME (batch4 block, restore ASSERTED on the stack): (a) IME up in landscape, Settings from the palette:
# panel full, keyboard hidden by design; (b) Esc closes: caret/focus restored AND the keyboard comes back
# (ime-restore2: it was up when the panel opened); (c) portrait with Settings open: panel still full.
land; sleep 2
adb shell input tap 900 300; sleep 2; adb shell input tap 900 300; sleep 2.5
IME1=$(imeup && echo yes || echo no); shot kpinset-ime-before
# THE CARET THIS ROW PROMISES TO FIND AGAIN, NAMED BEFORE THE PANEL OPENS. 'caret and editor focus restored' was read as
# `-n "$STP"` - the mere existence of a status line - which cannot tell a caret that came back from a field still showing
# its initial value. So the line is set explicitly first, and the read before Settings is what the read after Esc has to
# equal: a goto that never landed fails here, before anything is restored.
goto 15; sleep 1; texts kpib >/dev/null; SB=$(status kpib)
palcmd "Settings: Open Settings"; sleep 3
texts kis >/dev/null; SETA=$(grep -c 'Close settings' $OUT/kis.xml); IME2=$(imeup && echo yes || echo no)
is_land && ROTA=landscape || ROTA=portrait; shot kpinset-ime-settings                                                    # (a)
port; sleep 3; texts kisp >/dev/null; SETC=$(grep -c 'Close settings' $OUT/kisp.xml); shot kpinset-ime-port             # (c)
adb shell input keyevent 111; sleep 3                                        # Esc closes Settings while portrait
STP=$(status kb2p); shot kpinset-ime-port-after
IMEC=$(imeup && echo yes || echo no)                                         # restore on close, portrait
land; sleep 3
STB=$(status kb2x); IME3=$(imeup && echo yes || echo no); shot kpinset-ime-after   # (b) STB recorded-only
if [ -n "$DOCW" ]; then
  resn KPINSET-IME "(a) IME up in the editor in landscape (rotation $ROTA, before: $IME1, expect yes), Settings from the palette: panel full (Close settings node: $SETA), keyboard hidden by design ($IME2); (b) Esc: caret and editor focus restored (portrait status after Esc '$STP', which must equal the status read before Settings opened, '$SB'; the landscape status '$STB' is RECORDED ONLY and is asserted nowhere in this row), RESTORE ON CLOSE asserted: IME after close portrait=$IMEC landscape=$IME3 (expect yes - it was up when Settings opened, ime-restore2); (c) portrait with Settings open: panel still full (Close settings node: $SETC)" 0 "the fixture never got sp.py in front ($DOCW), so there was no editor to restore the keyboard into; (a) IME before: $IME1, Close settings nodes: $SETA, IME after close: $IMEC"
elif [ "$IME1" != yes ]; then
  resn KPINSET-IME "(a) IME up in the editor in landscape (rotation $ROTA, before: $IME1, expect yes), Settings from the palette: panel full (Close settings node: $SETA), keyboard hidden by design ($IME2); (b) Esc: caret and editor focus restored (portrait status after Esc '$STP', which must equal the status read before Settings opened, '$SB'; the landscape status '$STB' is RECORDED ONLY and is asserted nowhere in this row), RESTORE ON CLOSE asserted: IME after close portrait=$IMEC landscape=$IME3 (expect yes - it was up when Settings opened, ime-restore2); (c) portrait with Settings open: panel still full (Close settings node: $SETC)" 0 "the keyboard was not up before Settings opened (IME before: $IME1, Close settings nodes: $SETA), so \"restored on close\" had nothing to restore; IME after close: $IMEC"
else
  res KPINSET-IME "(a) IME up in the editor in landscape (rotation $ROTA, before: $IME1, expect yes), Settings from the palette: panel full (Close settings node: $SETA), keyboard hidden by design ($IME2); (b) Esc: caret and editor focus restored (portrait status after Esc '$STP', which must equal the status read before Settings opened, '$SB'; the landscape status '$STB' is RECORDED ONLY and is asserted nowhere in this row), RESTORE ON CLOSE asserted: IME after close portrait=$IMEC landscape=$IME3 (expect yes - it was up when Settings opened, ime-restore2); (c) portrait with Settings open: panel still full (Close settings node: $SETC)" $(echo "$SB" | grep -q '^Ln 15,' && [ "$STP" = "$SB" ] && [ "$IME1" = yes ] && [ "$SETA" -ge 1 ] && [ "$SETC" -ge 1 ] && { [ "$IMEC" = yes ] || [ "$IME3" = yes ]; } && echo 1 || echo 0) "kpib.xml (the caret before the panel opened), kis.xml kisp.xml kb2p.xml kb2x.xml (IME probes and panel nodes; the frames are judged in KPINSET-IME-VIS)"
fi
# KPINSET-IME-VIS: the frame half of KPINSET-IME. Split out so the hard row above keeps a PASS that only its
# probes earned and the picture judgement shows up as MANUAL instead of riding inside that PASS.
if [ -n "$DOCW" ]; then
  resn KPINSET-IME-VIS "(a) kpinset-ime-before.png: editor with the IME up in landscape; (b) kpinset-ime-after.png: no stale blank band left where the keyboard was, and kpinset-ime-port-after.png still draws sp.py; (c) kpinset-ime-settings.png / kpinset-ime-port.png: the Settings panel is full and the editor stays visible beside it (judged)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; the frames show that screen, not this row's subject"
else
  resm KPINSET-IME-VIS "(a) kpinset-ime-before.png: editor with the IME up in landscape; (b) kpinset-ime-after.png: no stale blank band left where the keyboard was, and kpinset-ime-port-after.png still draws sp.py; (c) kpinset-ime-settings.png / kpinset-ime-port.png: the Settings panel is full and the editor stays visible beside it (judged)" 1 "see kpinset-ime-before.png kpinset-ime-settings.png kpinset-ime-port.png kpinset-ime-port-after.png kpinset-ime-after.png"
fi
port; sleep 2

# OVERLAP with tools/qa/ts_settings_popup.sh TSS-ESC-TAB: same mechanism, different server. Here the
# completion members come from the local grammar (A. -> mro/one); there they come from tsserver over ssh
# (foo. -> alpha/beta). It is the same guard on both: Esc closes the popup without committing, Tab indents
# instead of accepting. A fix to one is a claim about the other - check both, because the remote path is
# the one that broke (run 47231175848) and a local-only fix reads green here while it is still red there.
# ASP-ESC-GUARD: the Esc accept-guard once on the stack: A. -> wait -> Esc closes the popup, the A. line
# untouched, caret unchanged (Col 3); Enter after is a plain newline.
adb shell input tap 400 600; sleep 2
type_dot; sleep 8; shot guardesc-before; LB=$(stlnr geb)
adb shell input keyevent 111; sleep 1; SM=$(status gem)
adb shell input keyevent 66; sleep 1.2; LA=$(status gea)
if [ -n "$DOCW" ]; then
  resn ASP-ESC-GUARD "A. -> wait -> Esc: popup closed, A. line untouched, caret unchanged (status '$SM', expect Ln $LB, Col 3) -> Enter: plain newline (status '$LA', expect Ln $((LB+1)), Col 1)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; it read: see guardesc-before.png"
else
  res ASP-ESC-GUARD "A. -> wait -> Esc: popup closed, A. line untouched, caret unchanged (status '$SM', expect Ln $LB, Col 3) -> Enter: plain newline (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$SM" | grep -q "Ln $LB, Col 3" && echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see guardesc-before.png"
fi

# ASP-TAB-GUARD: the Tab accept-guard once on the stack: A.zz (no matches) -> Tab inserts indent, commits nothing.
type_dot; key z; key z; sleep 4; shot guardtab-before; LB=$(stlnr gtb)
adb shell input keyevent 61; sleep 1.2; shot guardtab-after; LA=$(status gta)
if [ -n "$DOCW" ]; then
  resn ASP-TAB-GUARD "A.zz -> wait -> Tab: inserts indent, commits nothing (status '$LA', expect Ln $LB, Col 6-12), the A.zz line keeps its zz" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; it read: see guardtab-before.png guardtab-after.png"
else
  res ASP-TAB-GUARD "A.zz -> wait -> Tab: inserts indent, commits nothing (status '$LA', expect Ln $LB, Col 6-12), the A.zz line keeps its zz" $(echo "$LA" | grep -qE "Ln $LB, Col ([6-9]|1[0-2])" && echo 1 || echo 0) "see guardtab-before.png guardtab-after.png"
fi

# ASP-FILE: the saved file proves the four commits landed (WARMUP + IMEUP-EOF + IMEUP-MID + IMEDOWN)
ctrl s; sleep 3
PYNOSIG=""; dev_count PYN1 '^A\.mro\(\)$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="$COUNT_WHY"
dev_count PYN2 '^A\.one\(\)$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="${PYNOSIG:-$COUNT_WHY}"
PYN=$(( ${PYN1:-0} + ${PYN2:-0} ))
if [ -n "$PYNOSIG" ]; then
  resn ASP-FILE "saved sp.py holds one A.mro()|A.one() line per commit (expect 4: WARMUP + IMEUP-EOF + IMEUP-MID + IMEDOWN)" 0 "$PYNOSIG, so the saved file was never counted and this row measured nothing about the commits"
elif [ -n "$DOCW" ]; then
  resn ASP-FILE "saved sp.py holds one A.mro()|A.one() line per commit (lines=$PYN, expect 4: WARMUP + IMEUP-EOF + IMEUP-MID + IMEDOWN)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; it read: tail of sp.py"
else
  res ASP-FILE "saved sp.py holds one A.mro()|A.one() line per commit (lines=$PYN, expect 4: WARMUP + IMEUP-EOF + IMEUP-MID + IMEDOWN)" $([ "$PYN" = 4 ] && echo 1 || echo 0) "tail of sp.py"
fi

# SETTINGS-IME-TERM: the TERMINAL owns focus with the IME up -> Settings -> Esc: the terminal owns input again, the typed
# command runs in the shell, and the open file does not receive it.
#
# EACH LEG IS READ WHERE THE FACT LIVES, NOT FROM A PROXY. This row used to gate on the editor's status line, which is a
# proxy for "the editor got nothing" and says nothing about whether the SHELL got the characters - the actual claim. Run
# 48474482215 (eb7856c) reds the old row on that proxy while its frames show the real shape: no focus border on the pane,
# the IME's return key turned into a checkmark (IME_ACTION_DONE), zero "term: dropped" lines, sp.py with 0 zqx, and the
# next Ctrl+` re-opening the pane instead of closing it. The characters reached neither the shell nor the document.
#   leg 1  the terminal had the IME up before Settings opened                     (imeup)
#   leg 2  Settings opened                                                       (Close settings nodes)
#   leg 3  Esc closed it                                                         (dump tiaEsc, taken between Esc and the typing)
#   leg 4  the pane is still on screen                                           (dump tiaEsc)
#   leg 5  the app re-claimed input for the terminal after Esc                    (the 'term: handoff start' marker and the pane's 'term: focus ok' line, both counted only after Esc)
#   leg 6  the shell received the command: the file the typed command writes      (read back over adb)
#   leg 7  the document did not: sp.py holds no zqx                               (grep on the device)
# LEG 5 IS READ FROM THE APP'S OWN FOCUS LOG. goFocus(Focus.TERMINAL) logs "term: handoff start" (MainActivity.kt:2519)
# and the pane logs "term: focus ok after=" when it actually claims input (TerminalPane.kt:129), so a tree that re-claims
# focus has both lines between Esc and the next chord, and a tree that drops it has neither - run 48474482215 had exactly
# two handoff markers in the whole arm, at its two Ctrl+` presses, and none between Esc and the second chord.
ST0=$(stlnr tia0)                                                       # editor status BEFORE the terminal opens (the terminal panel hides the status bar)
adb shell input keycombination $CTRL 68; sleep 3                       # Ctrl+` opens/focuses the terminal
adb shell input tap 400 1300; sleep 2; IMT0=$(imeup_wait); shot term-ime-before
adb shell rm -f /sdcard/Download/kpzqx.txt                             # the marker file must not survive from an earlier run
LOG0=$(wc -l < "$OUT/logcat-full.txt")                                 # the log position before Settings opens: every focus line below is read after it
# THE RAIL ICON IS FOUND IN THE DUMP, NOT GUESSED. This was `input tap 60 915`, one run's pixel: a tap that misses
# leaves the terminal focused and the panel unopened, and everything after it measures a Settings panel that was never
# there. The palette is tried first - TERMCHORD-P proves in this same run that the chord opens it from the terminal
# without leaking into the shell - and the rail is the fallback, matched by its own label.
palcmd "Settings: Open Settings"; sleep 3; texts tis >/dev/null; TSET=$(grep -c 'Close settings' $OUT/tis.xml)
if [ "${TSET:-0}" -lt 1 ]; then tapt rs '(?i)settings'; sleep 3; texts tis >/dev/null; TSET=$(grep -c 'Close settings' $OUT/tis.xml); fi
SFOC=$(grep 'settings-ime keyboardUp=' "$OUT/logcat-full.txt" | tail -1 | sed -n 's/.*focus=\([A-Za-z]*\).*/\1/p')
shot term-ime-settings
LOGESC=$(wc -l < "$OUT/logcat-full.txt")                               # the log position at Esc: leg 5 counts only lines after it
adb shell input keyevent 111; sleep 1; texts tiaEsc >/dev/null         # THE DUMP BETWEEN ESC AND THE TYPING
TESC=$(grep -c 'Close settings' "$OUT/tiaEsc.xml"); TPESC=$(grep -c 'class="app.keyport.ide.TerminalPane"' "$OUT/tiaEsc.xml"); IMT1=$(imeup_wait)
txt "echo zqx > /sdcard/Download/kpzqx.txt"; sleep 1; key enter; sleep 2
texts tiaType >/dev/null; TQT=$(grep -c 'zqx' "$OUT/tiaType.xml"); shot term-ime-after
MK=$(adb shell cat /sdcard/Download/kpzqx.txt 2>/dev/null | tr -d '\r')
HS=$(awk -v n="$LOGESC" 'NR>n && /term: handoff start/' "$OUT/logcat-full.txt" | wc -l)
FOK=$(awk -v n="$LOGESC" 'NR>n && /term: focus ok after=/' "$OUT/logcat-full.txt" | wc -l)
FIRSTIN=$(awk -v n="$LOGESC" 'NR>n && /term: first input/' "$OUT/logcat-full.txt" | wc -l)
DROP=$(awk -v n="$LOGESC" 'NR>n && /term: dropped/' "$OUT/logcat-full.txt" | wc -l)
adb shell input keycombination $CTRL 68; sleep 2                       # back to the editor (on the unfixed tree this RE-OPENS the pane: focus was not TERMINAL)
ST1=$(stlnr tia1)
adb shell input tap 400 600; sleep 1; ctrl s; sleep 3
ZQNOSIG=""; dev_count ZQ zqx /sdcard/Documents/kpproj/sp.py || ZQNOSIG="$COUNT_WHY"
# A CELL MUST NOT REPORT A FAILED READ AND A VALUE FOR IT IN THE SAME BREATH: when the read is the thing that failed, the
# leg is dropped from the leg list and the NO-SIGNAL reason carries it, instead of printing the 0 a failed read looks like.
ZQLEG="sp.py zqx lines ${ZQ:-0}"; [ -z "$ZQNOSIG" ] || ZQLEG="sp.py zqx not read"
BADSET=""
[ "$IMT0" = yes ] || BADSET="the terminal did not have the IME up before Settings opened (IME up: ${IMT0:-none})"
[ -z "$BADSET" ] && [ "${TESC:-0}" != 0 ] && BADSET="Esc did not close Settings (Close settings nodes still ${TESC} in tiaEsc.xml)"
[ -z "$BADSET" ] && [ "${TPESC:-0}" -lt 1 ] && BADSET="no TerminalPane node in tiaEsc.xml after Esc, so there was no pane on screen to type into"
[ -z "$BADSET" ] && [ "${HS:-0}" -lt 1 ] && BADSET="the app never re-claimed input for the terminal after Esc: 0 'term: handoff start' markers and ${FOK:-0} 'term: focus ok' lines since Esc (focus was ${SFOC:-unread} when Settings opened), so nothing owned the keyboard and the command that followed ran nowhere"
[ -z "$BADSET" ] && [ "${FOK:-0}" -lt 1 ] && BADSET="focus was handed back ('term: handoff start' ${HS:-0}) but the pane never claimed it: 0 'term: focus ok' lines since Esc"
[ -z "$BADSET" ] && [ "$MK" != zqx ] && BADSET="the typed command never ran in the shell: the marker file reads '${MK:-absent}' after Esc, with ${FIRSTIN:-0} 'term: first input' and ${DROP:-0} 'term: dropped' line(s) since Esc"
[ -z "$BADSET" ] && [ "${ZQ:-0}" != 0 ] && BADSET="the characters went into the document instead: sp.py holds ${ZQ:-0} zqx line(s)"
LEGEV="IME up before Settings: ${IMT0:-none}; Close settings nodes when it was asked for: ${TSET:-0}; after Esc (tiaEsc.xml, taken before anything was typed): Close settings ${TESC:-0}, TerminalPane nodes ${TPESC:-0}, IME up ${IMT1:-none}; the command 'echo zqx > /sdcard/Download/kpzqx.txt' typed after Esc: marker file '${MK:-absent}', zqx nodes in the pane's dump ${TQT:-0}; app log since Esc: 'term: handoff start' ${HS:-0}, 'term: focus ok' ${FOK:-0}, 'term: first input' ${FIRSTIN:-0}, 'term: dropped' ${DROP:-0} (focus was ${SFOC:-unread} when Settings opened); ${ZQLEG}; editor status ${ST0:-none} -> ${ST1:-none} (recorded, not gated: the pane covers the status line)"
if [ -n "$DOCW" ]; then
  resn SETTINGS-IME-TERM "terminal focused with the IME up -> Settings -> Esc: the terminal owns input again (the app's own focus log), the typed command runs in the shell (marker file), and the document does not receive it" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; $LEGEV"
elif [ -n "$ZQNOSIG" ]; then
  resn SETTINGS-IME-TERM "terminal focused with the IME up -> Settings -> Esc: the terminal owns input again (the app's own focus log), the typed command runs in the shell (marker file), and the document does not receive it" 0 "$ZQNOSIG, so whether the characters reached the document was never read; the other legs read: $LEGEV"
elif [ "${TSET:-0}" -lt 1 ]; then
  resn SETTINGS-IME-TERM "terminal focused with the IME up -> Settings -> Esc: the terminal owns input again (the app's own focus log), the typed command runs in the shell (marker file), and the document does not receive it" 0 "the Settings panel was not in the dump after it was asked for (Close settings nodes: ${TSET:-none}), so there was no panel to close and no restore to measure; IME up before: ${IMT0:-none}"
else
  res SETTINGS-IME-TERM "terminal focused with the IME up -> Settings -> Esc: the terminal owns input again (the app's own focus log), the typed command runs in the shell (marker file), and the document does not receive it" $([ -z "$BADSET" ] && echo 1 || echo 0) "$([ -n "$BADSET" ] && echo "$BADSET; ")${LEGEV}"
fi
# SETTINGS-IME-TERM-VIS: the frame half of SETTINGS-IME-TERM (the zqx echo is a picture, not a read).
if [ -n "$DOCW" ]; then
  resn SETTINGS-IME-TERM-VIS "frame term-ime-after.png: the typed zqx is echoed in the TERMINAL and the terminal is the focused pane, the editor is unchanged (judged)" 0 "the fixture never got sp.py in front ($DOCW), so this row measured nothing; the frames show that screen, not this row's subject"
else
  resm SETTINGS-IME-TERM-VIS "frame term-ime-after.png: the typed zqx is echoed in the TERMINAL and the terminal is the focused pane, the editor is unchanged (judged)" 1 "term-ime-after.png"
fi

# SETTINGS-FOCUS-TREE: closing Settings returns input to whatever owned it before Settings opened. With the TREE owning
# it, the tree keeps the keys and the document must not receive them.
# THE MARKER AND THE TYPING LEG ARE CORROBORATION, NOT THE GATE. Run 48490961313 on 08403d6 passed this row on the bug it
# exists to catch: U+25C0 was in the header one node before and after, the typed zqxtree never reached sp.py, and 'term:
# first input' was 0. Nothing owning input satisfies "the document does not receive the typing" for free - the settings
# document was still the active one, so the characters went there or nowhere - and the marker only says the app's focus
# VALUE did not change, which the bug does not change either. So the old assertion could not go red on the bug.
# The gate is the app's own restore decision plus a key that has to arrive: settings-return names prevFocus and restored
# (MainActivity.kt:3535), and dispatchKeyEvent logs focus= for every D-pad up/down it sees (MainActivity.kt:1913), so a
# D-pad press after the close says which owner the app routed the key to.
# WHAT THE D-PAD LEG DOES NOT CATCH, from the red-first arm (run 48495097361 on kp-proof110, product 08403d6): that build
# logged "dpad-key code=20 action=1 focus=TREE edFocus=true" while the restore line said restored=EDITOR. The old code
# never changes the app's focus VALUE - it hands the editor real focus and the IME and leaves `focus` alone - so on that
# build the D-pad still says TREE and the marker still says TREE. The discriminating reading there is `restored`, the
# app's own record of where it sent input; the D-pad leg catches a different failure, keys routed to another owner while
# the line claims this one, and it is kept for that.
# AND THE KEYBOARD LEG IS NOT A FORMALITY. A keyboard raised over an owner that takes its keys from the activity is a real
# defect in a keyboard-first editor: it covers half the screen and the owner cannot use it. The fixed code sets
# keyboardUp=false in its else branch, so a fixed tree passes this leg; a tree that restores the right owner and raises
# the keyboard over it still fails, and that is the app's answer, not the row's opinion.
TMARK=$(printf '\342\227\200')                                        # U+25C0, the tree-focus marker in the sidebar header
# THE VERDICT IS A FUNCTION SO THE CONTROL CAN FEED IT. 1 = the app says the owner that had input got it back and a D-pad
# key reached the activity with that owner; 0 = it says otherwise; 2 = there is no reading to judge (no restore line, the
# owner never had focus, or no D-pad line at all), which is NO-SIGNAL and never a PASS.
sr_focus_ok() { # $1 the owner this row is about, $2 prevFocus, $3 restored, $4 keyboardUp, $5 the focus the D-pad key saw
  local want=$1
  [ -n "${2:-}" ] || { echo 2; return; }
  [ "$2" = "$want" ] || { echo 2; return; }
  [ -n "${5:-}" ] || { echo 2; return; }
  [ "${3:-}" = "$want" ] || { echo 0; return; }
  [ "${4:-}" = false ] || { echo 0; return; }
  [ "$5" = "$want" ] || { echo 0; return; }
  echo 1
}
adb shell input keycombination $CTRL 68; sleep 3                        # a terminal, so the keyboard is up before Settings
adb shell input tap 400 1300; sleep 1; IMTT0=$(imeup_wait)
tapt tftrail '(?i)^Files$'; sleep 2; texts tft >/dev/null               # the activity bar focuses the tree (showSidePanel -> goFocus(TREE))
TFOC1=$(grep -c "$TMARK" "$OUT/tft.xml")
TLOG0=$(wc -l < "$OUT/logcat-full.txt")
tapt tfs '(?i)settings'; sleep 3; texts tfs >/dev/null; TSETT=$(grep -c 'Close settings' $OUT/tfs.xml)
adb shell input keyevent 111; sleep 1; texts tfesc >/dev/null
TESC=$(grep -c 'Close settings' "$OUT/tfesc.xml"); TFOC2=$(grep -c "$TMARK" "$OUT/tfesc.xml"); IMTT1=$(imeup_wait)
TLINE=$(awk -v n="$TLOG0" 'NR>n && /settings-return/' "$OUT/logcat-full.txt" | tail -1)
TPREV=$(printf '%s' "$TLINE" | sed -n 's/.*prevFocus=\([A-Za-z]*\).*/\1/p')
TREST=$(printf '%s' "$TLINE" | sed -n 's/.*restored=\([A-Za-z]*\).*/\1/p')
TKB=$(printf '%s' "$TLINE" | sed -n 's/.*keyboardUp=\([a-z]*\).*/\1/p')
TD0=$(wc -l < "$OUT/logcat-full.txt"); adb shell input keyevent 20; sleep 1   # DPAD_DOWN: a key only the tree's own handler consumes
TDKEY=$(awk -v n="$TD0" 'NR>n && /dpad-key/' "$OUT/logcat-full.txt" | tail -1)
TDKF=$(printf '%s' "$TDKEY" | sed -n 's/.*focus=\([A-Za-z]*\).*/\1/p')
txt "zqxtree"; sleep 1; adb shell input tap 400 600; sleep 1; ctrl s; sleep 3
ZQTNOSIG=""; dev_count ZQT zqxtree /sdcard/Documents/kpproj/sp.py || ZQTNOSIG="$COUNT_WHY"
TZQLEG="sp.py zqxtree lines ${ZQT:-0}"; [ -z "$ZQTNOSIG" ] || TZQLEG="sp.py zqxtree not read"
TFIRST=$(awk -v n="$TLOG0" 'NR>n && /term: first input/' "$OUT/logcat-full.txt" | wc -l)
TOK=$(sr_focus_ok TREE "$TPREV" "$TREST" "$TKB" "$TDKF")
TEV="IME up before Settings: ${IMTT0:-none}; tree focus marker (U+25C0) before Settings: ${TFOC1:-0} node(s), after the close ${TFOC2:-0}; Close settings nodes when asked for: ${TSETT:-0}, after Esc ${TESC:-0}; IME up after: ${IMTT1:-none}; settings-return line: ${TLINE:-absent}; D-pad key after the close: ${TDKEY:-absent}; typed zqxtree then saved: ${TZQLEG}; 'term: first input' lines since Settings opened ${TFIRST:-0}"
# THE FIXTURE HAS TO HAVE REACHED THE STATE BEFORE THE ROW JUDGES ANYTHING, and Esc failing to close Settings leaves no
# close to judge, so those are NO-SIGNAL with the leg named - not a FAIL and not a PASS.
TNOSIG=""
[ -z "$DOCW" ] || TNOSIG="the fixture never got sp.py in front ($DOCW), so this row measured nothing"
[ -z "$TNOSIG" ] && [ "${IMTT0:-no}" != yes ] && TNOSIG="the keyboard was not up before Settings opened (IME up: ${IMTT0:-none}), so the close path had nothing to hand anywhere"
[ -z "$TNOSIG" ] && [ "${TSETT:-0}" -lt 1 ] && TNOSIG="the Settings panel never opened from the rail (Close settings nodes: ${TSETT:-0})"
[ -z "$TNOSIG" ] && [ "${TESC:-0}" != 0 ] && TNOSIG="Esc did not close Settings (Close settings nodes still ${TESC} in tfesc.xml), so there was no close for this row to judge"
[ -z "$TNOSIG" ] && [ -n "$ZQTNOSIG" ] && TNOSIG="$ZQTNOSIG, so whether the characters reached the document was never read"
[ -z "$TNOSIG" ] && [ "$TOK" = 2 ] && TNOSIG="there is no restore reading to judge: the app logged ${TLINE:-no settings-return line}, and the D-pad key logged ${TDKEY:-no dpad-key line}; prevFocus=${TPREV:-none} has to name the tree for this row to have a subject"
# EVERY FAILED LEG IS NAMED, NOT JUST THE LAST ONE THAT MATCHED. These were independent tests assigning one variable, so
# the last true one overwrote the rest: on 08403d6 the cell said "keyboardUp=true" and dropped restored=EDITOR, which is
# the defect the row exists for. A reader was told the lesser half.
TBAD=""
add_bad() { TBAD="${TBAD:+$TBAD; }$1"; }
[ -z "$TNOSIG" ] && [ "${TREST:-none}" != TREE ] && add_bad "the app's own restore line says restored=${TREST:-none}, so input did not go back to the tree that owned it"
[ -z "$TNOSIG" ] && [ "${TKB:-none}" != false ] && add_bad "the restore line says keyboardUp=${TKB:-none}: the tree takes its keys from the activity, so closing Settings should not have raised the keyboard over it"
[ -z "$TNOSIG" ] && [ -n "${TDKF:-}" ] && [ "$TDKF" != TREE ] && add_bad "a D-pad key after the close was routed with focus=${TDKF:-none}, so the tree did not keep the keys"
[ -z "$TNOSIG" ] && [ "${ZQT:-0}" != 0 ] && add_bad "the characters went into the document: sp.py holds ${ZQT:-0} zqxtree line(s) after Esc"
[ -z "$TNOSIG" ] && [ "$TOK" = 0 ] && [ -z "$TBAD" ] && add_bad "the restore reading does not hold: prevFocus=${TPREV:-none} restored=${TREST:-none} keyboardUp=${TKB:-none} and the D-pad key saw focus=${TDKF:-none}"
if [ -n "$TNOSIG" ]; then
  resn SETTINGS-FOCUS-TREE "closing Settings returns input to the tree that owned it: the app's own restore line names the tree it came from and the tree it went back to, a D-pad key after the close reaches the activity with the tree owning it, and the document does not receive the typing" 0 "$TNOSIG; $TEV"
else
  res SETTINGS-FOCUS-TREE "closing Settings returns input to the tree that owned it: the app's own restore line names the tree it came from and the tree it went back to, a D-pad key after the close reaches the activity with the tree owning it, and the document does not receive the typing" $([ -z "$TBAD" ] && echo 1 || echo 0) "$([ -n "$TBAD" ] && echo "$TBAD; ")${TEV}"
fi
# SETTINGS-FOCUS-PANEL: the side panel's half of the same contract - closing Settings returns input to what owned it.
# THE APP'S OWN LINE IS THE READING, AND THE HEADER GLYPH IS NOT. Run 48490961313 on 08403d6 read MANUAL NO-SIGNAL here
# because the panel's header carried no U+25C0 before Settings opened, while the app's own line for the same close said
# "settings-return prevFocus=PANEL restored=EDITOR imeWasUp=true keyboardUp=true": the app knew the panel owned input and
# the dump could not see it. A precondition the app's own instrumentation contradicts is not a reason to judge nothing,
# it is the wrong precondition. The glyph stays in the evidence as corroboration (three headers can carry it - the
# panel's title at MainActivity.kt:1642, the sidebar's folder name at :1764 and the remote tree's "SFTP <status>" at
# :1568 - so a bare glyph never said whose focus it marked); prevFocus, restored and a D-pad key do.
adb shell input keycombination $CTRL 68; sleep 3                        # a terminal, so the keyboard is up before Settings
adb shell input tap 400 1300; sleep 1; IMTP0=$(imeup_wait)
adb shell rm -f /sdcard/Download/kppanel.txt
tapt pnrail '(?i)^Search$'; sleep 2; texts pnt >/dev/null               # activity bar: showSidePanel(SEARCH) -> goFocus(PANEL)
PHDR1=$(grep -o 'text="Search[^"]*"' "$OUT/pnt.xml" | grep -c "$TMARK")
PLOG0=$(wc -l < "$OUT/logcat-full.txt")
tapt pns '(?i)settings'; sleep 3; texts pns >/dev/null; PSET=$(grep -c 'Close settings' $OUT/pns.xml)
adb shell input keyevent 111; sleep 2; texts pnesc >/dev/null
PESC=$(grep -c 'Close settings' "$OUT/pnesc.xml"); PHDR2=$(grep -o 'text="Search[^"]*"' "$OUT/pnesc.xml" | grep -c "$TMARK"); PIMT=$(imeup && echo yes || echo no)
PLINE=$(awk -v n="$PLOG0" 'NR>n && /settings-return/' "$OUT/logcat-full.txt" | tail -1)
PPREV=$(printf '%s' "$PLINE" | sed -n 's/.*prevFocus=\([A-Za-z]*\).*/\1/p')
PREST=$(printf '%s' "$PLINE" | sed -n 's/.*restored=\([A-Za-z]*\).*/\1/p')
PIMEW=$(printf '%s' "$PLINE" | sed -n 's/.*imeWasUp=\([a-z]*\).*/\1/p')
PKB=$(printf '%s' "$PLINE" | sed -n 's/.*keyboardUp=\([a-z]*\).*/\1/p')
PD0=$(wc -l < "$OUT/logcat-full.txt"); adb shell input keyevent 20; sleep 1   # DPAD_DOWN: a key only the panel's own handler consumes
PDKEY=$(awk -v n="$PD0" 'NR>n && /dpad-key/' "$OUT/logcat-full.txt" | tail -1)
PDKF=$(printf '%s' "$PDKEY" | sed -n 's/.*focus=\([A-Za-z]*\).*/\1/p')
txt "zqxpanel"; sleep 1; adb shell input tap 400 600; sleep 1; ctrl s; sleep 2
PZQNOSIG=""; dev_count PZQ zqxpanel /sdcard/Documents/kpproj/sp.py || PZQNOSIG="$COUNT_WHY"
PZQLEG="sp.py zqxpanel lines ${PZQ:-0}"; [ -z "$PZQNOSIG" ] || PZQLEG="sp.py zqxpanel not read"
POK=$(sr_focus_ok PANEL "$PPREV" "$PREST" "$PKB" "$PDKF")
PEV="IME up before Settings: ${IMTP0:-none}; panel header 'Search'+U+25C0 before Settings: ${PHDR1:-0} node(s), after the close ${PHDR2:-0}; Close settings nodes when asked for: ${PSET:-0}, after Esc ${PESC:-0}, IME up ${PIMT:-none}; settings-return line: ${PLINE:-absent}; D-pad key after the close: ${PDKEY:-absent}; typed zqxpanel then saved: ${PZQLEG}"
PNOSIG=""
[ -z "$DOCW" ] || PNOSIG="the fixture never got sp.py in front ($DOCW), so this row measured nothing"
[ -z "$PNOSIG" ] && [ "${PSET:-0}" -lt 1 ] && PNOSIG="the Settings panel never opened from the rail (Close settings nodes: ${PSET:-0})"
[ -z "$PNOSIG" ] && [ "${PESC:-0}" != 0 ] && PNOSIG="Esc did not close Settings (Close settings nodes still ${PESC} in pnesc.xml), so there was no close for this row to judge"
[ -z "$PNOSIG" ] && [ -n "$PZQNOSIG" ] && PNOSIG="$PZQNOSIG, so whether the characters reached the document was never read"
[ -z "$PNOSIG" ] && [ "$POK" = 2 ] && PNOSIG="there is no restore reading to judge: the app logged ${PLINE:-no settings-return line}, and the D-pad key logged ${PDKEY:-no dpad-key line}; prevFocus=${PPREV:-none} has to name the panel for this row to have a subject"
PBAD=""
[ -z "$PNOSIG" ] && [ "${PREST:-none}" != PANEL ] && add_bad "the app's own restore line says restored=${PREST:-none}, so input did not go back to the panel that owned it"
[ -z "$PNOSIG" ] && [ "${PIMEW:-none}" != true ] && add_bad "the restore line says imeWasUp=${PIMEW:-none}, but the keyboard was up when Settings opened"
[ -z "$PNOSIG" ] && [ "${PKB:-none}" != false ] && add_bad "the restore line says keyboardUp=${PKB:-none}: the panel takes no text, so closing Settings should not have raised the keyboard for it"
[ -z "$PNOSIG" ] && [ -n "${PDKF:-}" ] && [ "$PDKF" != PANEL ] && add_bad "a D-pad key after the close was routed with focus=${PDKF:-none}, so the panel did not keep the keys"
[ -z "$PNOSIG" ] && [ "${PZQ:-0}" != 0 ] && add_bad "the characters went into the document: sp.py holds ${PZQ:-0} zqxpanel line(s) after Esc, so input was handed to the editor instead of to the panel the user was in"
[ -z "$PNOSIG" ] && [ "$POK" = 0 ] && [ -z "$PBAD" ] && add_bad "the restore reading does not hold: prevFocus=${PPREV:-none} restored=${PREST:-none} keyboardUp=${PKB:-none} and the D-pad key saw focus=${PDKF:-none}"
if [ -n "$PNOSIG" ]; then
  resn SETTINGS-FOCUS-PANEL "closing Settings returns input to the side panel that owned it: the app's own restore line names the panel it came from and the panel it went back to, a D-pad key after the close reaches the activity with the panel owning it, and the document does not receive the typing" 0 "$PNOSIG; $PEV"
else
  res SETTINGS-FOCUS-PANEL "closing Settings returns input to the side panel that owned it: the app's own restore line names the panel it came from and the panel it went back to, a D-pad key after the close reaches the activity with the panel owning it, and the document does not receive the typing" $([ -z "$PBAD" ] && echo 1 || echo 0) "$([ -n "$PBAD" ] && echo "$PBAD; ")${PEV}"
fi
# THE CONTROL FEEDS BOTH VERDICTS THE CASES THEY MUST REFUSE. Every case here is a reading this row could plausibly get:
# the unfixed tree's own answers (restored=EDITOR, the key routed to EDITOR), a keyboard raised over an owner that takes
# no text, keys that reached another owner, and the three ways there is nothing to judge at all.
res SETTINGS-FOCUS-RESTORE-CTL "the SETTINGS-FOCUS-TREE and SETTINGS-FOCUS-PANEL verdicts refuse a restore that went to the editor, a keyboard raised over an owner that takes no text, and keys routed to another owner, and report nothing to judge without a restore line, without the owner in front and without a D-pad line" $([ "$(sr_focus_ok TREE TREE TREE false TREE)" = 1 ] && [ "$(sr_focus_ok PANEL PANEL PANEL false PANEL)" = 1 ] && [ "$(sr_focus_ok TREE TREE EDITOR true TREE)" = 0 ] && [ "$(sr_focus_ok PANEL PANEL EDITOR true PANEL)" = 0 ] && [ "$(sr_focus_ok TREE TREE TREE true TREE)" = 0 ] && [ "$(sr_focus_ok TREE TREE TREE false EDITOR)" = 0 ] && [ "$(sr_focus_ok TREE '' '' '' '')" = 2 ] && [ "$(sr_focus_ok TREE EDITOR EDITOR false EDITOR)" = 2 ] && [ "$(sr_focus_ok TREE TREE TREE false '')" = 2 ] && echo 1 || echo 0) "tree restored to the tree -> 1; panel restored to the panel -> 1; the unfixed tree as run 48495097361 logged it (prevFocus=TREE restored=EDITOR keyboardUp=true, D-pad focus=TREE) -> 0; the unfixed panel as it logged it -> 0; keyboardUp=true over the tree -> 0; the key routed to another owner while the line claims the tree -> 0; no restore line -> 2; the tree never had focus -> 2; no D-pad line -> 2"

# SETTINGS-FOCUS-NOKB: the same close with the KEYBOARD ALREADY DOWN when Settings opened. The fix owner's trace found a
# second half to the defect here: with imeWasUp false, onDispose restored nothing at all - no state, no focus - and keys
# landed on the window root.
# THE TYPING LEG ASKED FOR SOMETHING NEITHER A USER NOR THE INSTRUMENT CAN DO. On the fixed tree (run 48492835670, 4dfc7b1)
# the app's own line read "prevFocus=TERMINAL restored=TERMINAL imeWasUp=false keyboardUp=false" - the restore the row
# exists for, correct - and the row still red'd, because it typed into a terminal with no keyboard up and the injected text
# reached nothing. SETTINGS-IME-TERM is the control for that: with the IME up the same injected text reaches the shell and
# writes its marker, so the instrument works and the difference is the keyboard, not the app. A row that can only go green
# on a correct app by doing something the app was asked not to do is not measuring the app.
# So the two legs are separate. The restore leg is the app's own line and stands on its own always. The typing leg runs
# only with a keyboard up: when the close leaves it down, the row raises it by tapping the terminal's own bounds - the way
# a person would - and types after that. A keyboard that will not come up is NO-SIGNAL naming the keyboard, never a FAIL.
# 1 = the app's own line restores the terminal with the keyboard still down, 0 = it says otherwise, 2 = there is no
# reading to judge (no line, or the terminal never owned input).
sr_nokb_ok() { # $1 prevFocus, $2 restored, $3 imeWasUp, $4 keyboardUp
  [ -n "${1:-}" ] || { echo 2; return; }
  [ "$1" = TERMINAL ] || { echo 2; return; }
  [ "${2:-}" = TERMINAL ] || { echo 0; return; }
  [ "${3:-}" = false ] || { echo 0; return; }
  [ "${4:-}" = false ] || { echo 0; return; }
  echo 1
}
# 1 = the keyboard came up and the typed command reached the shell without reaching the document, 0 = it did not, 2 = the
# keyboard never came up, so the typing leg could not run at all.
sr_type_ok() { # $1 the IME after the raise (yes/no), $2 the marker file's contents, $3 what the command writes, $4 doc hits
  [ "${1:-}" = yes ] || { echo 2; return; }
  [ "${2:-}" = "${3:-}" ] || { echo 0; return; }
  [ "${4:-0}" = 0 ] || { echo 0; return; }
  echo 1
}
# THE TAP LEG HAS ITS OWN VERDICT, BECAUSE THE TWO WAYS IT CAN FAIL ARE NOT THE SAME FINDING. The app is supposed to raise
# the IME when the pane is tapped: TerminalPane.kt:75-82 handles ACTION_DOWN over the whole view rect with requestFocus plus
# onTapped, and MainActivity.kt:2595-2601 sets focus TERMINAL and calls showSoftInput. So a tap that landed on the pane with
# the keyboard staying down is a product failure naming the keyboard (0), while a tap the row never sent is NO-SIGNAL (2) -
# it says nothing about the app at all. Run 3's cell reported the second as the first.
# 1 = the keyboard is up, 0 = a tap reached the pane and the keyboard stayed down, 2 = no tap ever reached the pane.
sr_tap_ok() { # $1 the IME after the taps (yes/no), $2 how many taps were actually sent
  [ "${1:-}" = yes ] && { echo 1; return; }
  [ "${2:-0}" -ge 1 ] 2>/dev/null && { echo 0; return; }
  echo 2
}
NMARK=nokb
adb shell input keycombination $CTRL 68; sleep 3
adb shell input tap 400 1300; sleep 1
adb shell input keyevent 4; sleep 2; IMTN1=$(imeup && echo yes || echo no)   # the IMEDOWN row's own sequence: BACK hides the keyboard
texts nkb >/dev/null; NKBTP=$(grep -c 'class="app.keyport.ide.TerminalPane"' "$OUT/nkb.xml")
adb shell rm -f /sdcard/Download/kpnokb.txt
NLOG0=$(wc -l < "$OUT/logcat-full.txt")
tapt nks '(?i)settings'; sleep 3; texts nks >/dev/null; NSET=$(grep -c 'Close settings' $OUT/nks.xml)
adb shell input keyevent 111; sleep 2; texts nkesc >/dev/null
NESC=$(grep -c 'Close settings' "$OUT/nkesc.xml"); NIMT=$(imeup && echo yes || echo no)
NLINE=$(awk -v n="$NLOG0" 'NR>n && /settings-return/' "$OUT/logcat-full.txt" | tail -1)
NPREV=$(printf '%s' "$NLINE" | sed -n 's/.*prevFocus=\([A-Za-z]*\).*/\1/p')
NREST=$(printf '%s' "$NLINE" | sed -n 's/.*restored=\([A-Za-z]*\).*/\1/p')
NIMEW=$(printf '%s' "$NLINE" | sed -n 's/.*imeWasUp=\([a-z]*\).*/\1/p')
NKB=$(printf '%s' "$NLINE" | sed -n 's/.*keyboardUp=\([a-z]*\).*/\1/p')
NROK=$(sr_nokb_ok "$NPREV" "$NREST" "$NIMEW" "$NKB")
# THE TAP THAT RAISES THE KEYBOARD IS AIMED AT THE PANE'S OWN CONTENT-DESC, AND ITS FAILURE IS NOT SWALLOWED.
# This block used to read `tapt nkesc 'class="app.keyport.ide.TerminalPane"' || true`. tap_text matches a node's text= or
# content-desc= only, so a selector spelling a class attribute can never match either: tap_text exited 1, the "|| true"
# turned that into a silent no-op, and NO TAP WAS EVER SENT. Run 3's cell then reported NO-SIGNAL naming the keyboard when
# the truth was that the row never touched the screen. The pane's content-desc is 'KeyPort shell: ...' (nkesc.xml: one
# TerminalPane node, focused=true, bounds [121,453][1080,2334]), which is what the selector names now, and a tap that cannot
# be aimed is NO-SIGNAL naming the selector, never a quiet no-op. Two attempts are reported because Android can refuse
# showSoftInput from a view focused before the user pressed BACK: if the second tap also leaves the keyboard down, the cell
# says where each attempt landed, and that refusal is a product question rather than a row artefact. There is deliberately
# no fallback to raising the keyboard by chord - the row would then stop testing the tap.
NOKB_SEL='KeyPort shell'
NIMTR=no; NMK=""; NTAP1=unaimed; NTAP2=not-tried; NFOC1=absent; NFOC2=absent; NTAPWHY=""
if [ "$NROK" = 1 ]; then
  if ! dump nkaim >/dev/null; then
    NTAPWHY="the dump of the terminal after the close could not be read ($(dump_reason)), so the tap could not be aimed"
  elif ! grep -q "content-desc=\"[^\"]*$NOKB_SEL" "$OUT/nkaim.xml"; then
    NTAPWHY="no tap was sent: the selector '$NOKB_SEL' matches no node's content-desc in nkaim.xml ($(grep -c '<node ' "$OUT/nkaim.xml") nodes, $(grep -c 'app.keyport.ide.TerminalPane' "$OUT/nkaim.xml") TerminalPane)"
  elif tapt nkaim "$NOKB_SEL"; then
    NTAP1=sent; if dump nkaim2 >/dev/null; then NFOC1=$(pane_focus nkaim2); else NFOC1=unreadable; fi
    NIMTR=$(imeup_wait)
    if [ "$NIMTR" != yes ]; then
      if tapt nkaim2 "$NOKB_SEL"; then
        NTAP2=sent; if dump nkaim3 >/dev/null; then NFOC2=$(pane_focus nkaim3); else NFOC2=unreadable; fi
        NIMTR=$(imeup_wait)
      else
        NTAP2=unaimed
      fi
    fi
  else
    NTAPWHY="no tap was sent: '$NOKB_SEL' matched the pane in nkaim.xml but the tap could not be aimed from the dump it took for itself (see $OUT/dump-stats.txt)"
  fi
  if [ "$NIMTR" = yes ]; then
    txt "echo $NMARK > /sdcard/Download/kpnokb.txt"; sleep 1; key enter; sleep 2
    NMK=$(adb shell cat /sdcard/Download/kpnokb.txt 2>/dev/null | tr -d '\r')
  fi
fi
adb shell input tap 400 600; sleep 1; ctrl s; sleep 2
# THE DOCUMENT READ IS A READ, NOT A GUESS. `adb shell grep -c ... || true` printed nothing when the read itself failed -
# a missing file, a dead adb - and an empty NZQ reads as 0, which is this row's PASS condition for the document. The file
# is pulled and counted here instead, so a read that did not happen is NO-SIGNAL rather than evidence the document was clean.
NZQ=0; NZDOC=no
if adb exec-out cat /sdcard/Documents/kpproj/sp.py > "$OUT/nkdoc.py" 2>/dev/null && [ -s "$OUT/nkdoc.py" ]; then
  NZDOC=yes; NZQ=$(awk -v m="$NMARK" 'index($0,m){n++} END{print n+0}' "$OUT/nkdoc.py")
fi
NTAPN=0; [ "$NTAP1" = sent ] && NTAPN=$((NTAPN+1)); [ "$NTAP2" = sent ] && NTAPN=$((NTAPN+1))
NTAPOK=$(sr_tap_ok "$NIMTR" "$NTAPN")
NTYP=$(sr_type_ok "$NIMTR" "$NMK" "$NMARK" "$NZQ")
NEV="keyboard down after BACK: ${IMTN1:-none} (TerminalPane nodes ${NKBTP:-0}); Close settings nodes when asked for: ${NSET:-0}; after Esc: Close settings ${NESC:-0}, IME up ${NIMT:-none}; settings-return line: ${NLINE:-absent}; tap on the pane by content-desc '$NOKB_SEL': attempt 1 ${NTAP1} (pane focused ${NFOC1}), attempt 2 ${NTAP2} (pane focused ${NFOC2}), keyboard raised: ${NIMTR:-no}${NTAPWHY:+; $NTAPWHY}; the command typed after that: marker file '${NMK:-absent}'; sp.py read back: ${NZDOC}, ${NMARK} lines ${NZQ:-0}"
NNOSIG=""
[ -z "$DOCW" ] || NNOSIG="the fixture never got sp.py in front ($DOCW), so this row measured nothing"
[ -z "$NNOSIG" ] && [ "${IMTN1:-yes}" != no ] && NNOSIG="the keyboard was still up after BACK (IME up: ${IMTN1:-none}), so this row never reached the no-keyboard case"
[ -z "$NNOSIG" ] && [ "${NKBTP:-0}" -lt 1 ] && NNOSIG="the BACK that hid the keyboard also took the terminal pane off screen (no TerminalPane node in nkb.xml), so there was no prior owner to restore"
[ -z "$NNOSIG" ] && [ "${NSET:-0}" -lt 1 ] && NNOSIG="the Settings panel never opened from the rail (Close settings nodes: ${NSET:-0})"
[ -z "$NNOSIG" ] && [ "${NESC:-0}" != 0 ] && NNOSIG="Esc did not close Settings (Close settings nodes still ${NESC} in nkesc.xml), so there was no close for this row to judge"
[ -z "$NNOSIG" ] && [ "$NROK" = 2 ] && NNOSIG="there is no restore reading to judge: the app logged ${NLINE:-no settings-return line}, and prevFocus=${NPREV:-none} has to name the terminal for this row to have a subject"
NBAD=""
[ -z "$NNOSIG" ] && [ "$NROK" = 0 ] && [ "${NREST:-none}" != TERMINAL ] && NBAD="the restore line says restored=${NREST:-none}, so the prior owner was not restored (the defect this row exists for is restored=none)"
[ -z "$NBAD" ] && [ -z "$NNOSIG" ] && [ "$NROK" = 0 ] && [ "${NIMEW:-none}" != false ] && NBAD="the restore line says imeWasUp=${NIMEW:-none}, but the keyboard was down when Settings opened"
[ -z "$NBAD" ] && [ -z "$NNOSIG" ] && [ "$NROK" = 0 ] && [ "${NKB:-none}" != false ] && NBAD="the restore line says keyboardUp=${NKB:-none}: the keyboard was down before Settings opened and must not be raised by closing it"
NTYBAD=""
[ -z "$NBAD" ] && [ -z "$NNOSIG" ] && [ "$NTYP" = 0 ] && [ "${NMK:-}" != "$NMARK" ] && NTYBAD="the restore is right but the typing did not reach the terminal: with the keyboard up the marker file reads '${NMK:-absent}' after the command"
[ -z "$NTYBAD" ] && [ -z "$NBAD" ] && [ -z "$NNOSIG" ] && [ "$NTYP" = 0 ] && [ "${NZQ:-0}" != 0 ] && NTYBAD="the restore is right but the characters went into the document: sp.py holds ${NZQ:-0} ${NMARK} line(s)"
# A TAP THAT LANDED ON THE PANE AND LEFT THE KEYBOARD DOWN IS THE APP FAILING, so it is a FAIL naming the keyboard - not the
# NO-SIGNAL this row reported for it in run 3, when in fact no tap had been sent. A tap the row never sent is the other
# case, and that one stays NO-SIGNAL naming the selector.
NTAPBAD=""
[ -z "$NBAD" ] && [ -z "$NNOSIG" ] && [ "$NTAPOK" = 0 ] && NTAPBAD="a tap landed on the terminal pane and the keyboard stayed down: attempt 1 ${NTAP1} (pane focused ${NFOC1}), attempt 2 ${NTAP2} (pane focused ${NFOC2}), IME up ${NIMTR:-no} after both. The app is supposed to raise it on ACTION_DOWN over the pane's own rect (TerminalPane.kt:75-82 requestFocus + onTapped, MainActivity.kt:2595-2601 showSoftInput); if Android is refusing showSoftInput because the IME was hidden by the user's BACK, that is the product question the fix owner named, not a row artefact"
if [ -n "$NNOSIG" ]; then
  resn SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 0 "$NNOSIG; $NEV"
elif [ -n "$NBAD" ]; then
  res SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 0 "$NBAD; $NEV"
elif [ -n "$NTAPBAD" ]; then
  res SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 0 "$NTAPBAD; $NEV"
elif [ -n "$NTYBAD" ]; then
  res SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 0 "$NTYBAD; $NEV"
elif [ "$NTAPOK" = 2 ]; then
  resn SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 0 "the typing leg did not run because no tap reached the terminal pane (${NTAPWHY:-the tap could not be aimed}); the restore leg passed on the app's own line; $NEV"
elif [ "$NZDOC" != yes ]; then
  resn SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 0 "the document could not be read back after the typing (sp.py pulled to nkdoc.py: ${NZDOC}), so there is no reading of whether the characters went into the document; the restore leg passed on the app's own line; $NEV"
else
  res SETTINGS-FOCUS-NOKB "closing Settings with the keyboard already down restores the prior owner instead of nothing (the app's own restore line, imeWasUp=false), and once the keyboard is raised the typing reaches that owner and not the document" 1 "$NEV"
fi
# THE CONTROL FEEDS BOTH LEGS THE CASES THEY MUST REFUSE, including the two that made this row red on a correct app: the
# restore line right and the typing still failing, and a keyboard that will not come up. Those two are not the same any
# more: a tap that landed on the pane and left the keyboard down is the app failing (0), and a keyboard the row never
# managed to tap for is NO-SIGNAL (2).
res SETTINGS-FOCUS-NOKB-CTL "the SETTINGS-FOCUS-NOKB verdicts refuse a restore that went nowhere, a keyboard raised by the close, a tap that landed on the pane with the keyboard staying down, a restore with no typing behind it, and report nothing to judge without a restore line, without a tap that reached the pane, or without a keyboard that can be raised" $([ "$(sr_nokb_ok TERMINAL TERMINAL false false)" = 1 ] && [ "$(sr_nokb_ok TERMINAL none false false)" = 0 ] && [ "$(sr_nokb_ok TERMINAL TERMINAL true false)" = 0 ] && [ "$(sr_nokb_ok TERMINAL TERMINAL false true)" = 0 ] && [ "$(sr_nokb_ok EDITOR EDITOR false false)" = 2 ] && [ "$(sr_nokb_ok '' '' '' '')" = 2 ] && [ "$(sr_tap_ok yes 1)" = 1 ] && [ "$(sr_tap_ok yes 0)" = 1 ] && [ "$(sr_tap_ok no 1)" = 0 ] && [ "$(sr_tap_ok no 2)" = 0 ] && [ "$(sr_tap_ok no 0)" = 2 ] && [ "$(sr_type_ok yes nokb nokb 0)" = 1 ] && [ "$(sr_type_ok yes absent nokb 0)" = 0 ] && [ "$(sr_type_ok yes nokb nokb 1)" = 0 ] && [ "$(sr_type_ok no absent nokb 0)" = 2 ] && echo 1 || echo 0) "restored to the terminal with the keyboard down -> 1; restored=none -> 0; imeWasUp=true -> 0; keyboardUp=true -> 0; the terminal never owned input -> 2; no restore line -> 2; a tap landed and the keyboard came up -> 1; the keyboard was already up so no tap was needed -> 1; a tap landed and the keyboard stayed down -> 0; two taps landed and the keyboard stayed down -> 0; no tap ever reached the pane -> 2; keyboard up and the marker written -> 1; restore right but no marker -> 0; restore right but the document took it -> 0; the keyboard never came up -> 2"

# SETTINGS-PANEL-OPEN: the panel itself, from both entry paths. Every restore row above is NO-SIGNAL when the panel is
# not in the dump, and nothing said whether the panel opens at all: run 48368408618 found 0 'Close settings' nodes from
# the palette and 0 from the rail, and no row could report that. The close control carries contentDescription "Close
# settings" (Icons.kt:54, desc set at MainActivity.kt:1067), so a readable KeyPort dump carries it whenever the panel is
# open. A dump that could not be read, or that is another app's window, is NO-SIGNAL: this row judges a screen it has to
# be able to see.
ppal() { # $1 = dump name -> "noread", or the number of Close settings nodes in a KeyPort window
  texts "$1" >/dev/null
  [ -s "$OUT/$1.xml" ] || { echo noread; return; }
  grep -q 'package="app.keyport.ide"' "$OUT/$1.xml" || { echo "notkeyport:$(grep -o 'package="[^"]*"' "$OUT/$1.xml" | head -1)"; return; }
  grep -c 'Close settings' "$OUT/$1.xml"
}
palcmd "Settings: Open Settings"; sleep 3; PP=$(ppal setpal); shot settings-panel-palette
adb shell input keyevent 111; sleep 2
PR=noread
case "$PP" in
  0) # the palette path did not put the panel on screen, so try the rail before calling it: the icon is located in the
     # dump, never tapped at a pixel.
     tapt sr '(?i)settings' || true; sleep 3; PR=$(ppal setrail); shot settings-panel-rail
     adb shell input keyevent 111; sleep 2 ;;
esac
# The palette path decides it when it worked; the rail is only read when the palette left the panel off screen, so a
# success there must never be turned into NO-SIGNAL by a rail count that was never taken.
PANEL_OK=''
case "$PP" in
  noread|notkeyport*)
    PANEL_WHY="the screen could not be read as KeyPort after opening Settings (palette: $PP, rail: $PR; $(dump_reason)), so this row cannot see the panel it judges" ;;
  *)
    if [ "${PP:-0}" -ge 1 ]; then
      PANEL_OK=1; PANEL_EV="Close settings nodes after 'Settings: Open Settings': $PP (expect 1+)"
    elif [ "${PR:-0}" -ge 1 ] 2>/dev/null; then
      PANEL_OK=1; PANEL_EV="the palette path left 0 nodes; the rail icon opened it: $PR (expect 1+)"
    elif [ "$PR" = 0 ]; then
      PANEL_OK=0; PANEL_EV="no Close settings node from either path (palette: 0, rail: 0), so the panel did not open"
    else
      PANEL_WHY="the screen could not be read as KeyPort after opening Settings from the rail (palette: $PP, rail: $PR; $(dump_reason)), so this row cannot see the panel it judges"
    fi ;;
esac
if [ -z "$PANEL_OK" ]; then
  resn SETTINGS-PANEL-OPEN "the Settings panel opens from the palette or the rail and the dump carries its close control" 0 "$PANEL_WHY"
else
  res SETTINGS-PANEL-OPEN "the Settings panel opens from the palette or the rail and the dump carries its close control" "$PANEL_OK" "$PANEL_EV"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
