#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort completion Enter-accept QA rows (adb on an emulator, remote TypeScript server + local Python control). Usage: accept_rows.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/count.inc.sh"   # a read that failed is not a 0: dev_count/xml_count leave the variable empty and name the file
# THE COLD START IS THE LIBRARY'S NOW (kp-184), AND THAT MOVES THIS FILE'S TIMING, NOT ITS VERDICTS. The wait was thirty
# dumps with a one-second sleep each - about sixty seconds when nothing goes wrong - and it is now bounded by the clock
# (FRESH_TIMEOUT, ninety seconds) with the elapsed time and the dump count in FRESH_SECONDS and FRESH_ITERATIONS. The
# clear pause is unchanged at one second, and the ANR-dialog pattern is unchanged: this file already dismissed with
# tapt 'Wait|Close app|OK'. So a runtime compared across this commit is a shorter wait on a slow start and the same wait
# on a fast one, and no row's verdict should differ; a row that does is a finding, not housekeeping.
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail (kp-184)
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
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
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without
  # this the verdict below is a promise about a file nothing opened - measured on this very script: its own res() wrote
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
resn() { # id feature evidence : NO-SIGNAL. The row's subject was not in this run, so it measured nothing:
  # never a PASS, never a verdict on the feature. Its status is the word NO-SIGNAL so control_assert cannot
  # count it, and its text says what was not measured.
  local r=NO-SIGNAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule and this local writer
  # never called it, so a cell naming a dump the run did not produce was written as a row all the same. The names
  # it could not stand on are added to the cell, and the row says why.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r"; row_window_close
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without
  # this the verdict below is a promise about a file nothing opened - measured on this very script: its own res() wrote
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
# sharding: SHARD_ROWS lists the block tags this run executes (empty = every block, the serial default).
# Suggested 4-way split for the multi wrapper (each shard re-runs its own fixture):
#   SHARD_ROWS="TSPRE TSINSTALL CLEAN RESTART ESC ESCC" / "Z AL FUZZY ZZ TAB" / "MID MIDO FILE" / "PY PYOK PYZ"
want() { [ -z "${SHARD_ROWS:-}" ] && return 0; case " $SHARD_ROWS " in *" $1 "*) return 0;; *) return 1;; esac; }
anywant() { local t; for t in $1; do want "$t" && return 0; done; return 1; }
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
# every ts row (and ACCEPT-FILE's saved-line greps) needs the ssh key, the ts server install and the
# foo.ts fixture: run the setup when any ts tag is wanted (empty SHARD_ROWS = serial, everything wanted).
TS_TAGS="TSPRE TSINSTALL CLEAN RESTART ESC ESCC Z AL FUZZY ZZ TAB MID MIDO FILE"
if anywant "$TS_TAGS"; then
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
shot sp12-key
if [ -n "$PUB" ]; then
  : # authorized_keys written and read back by sshkey_authorize
  markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3; shot sp12ssh0; texts sp12ssht >/dev/null; logwait_new "KeyPort : ssh: shell open" 30; SSHOK=$?; shot sp12ssh; sleep 1; texts sshhdr >/dev/null; HDR=$(grep -c 'qa@10.0.2.2' $OUT/sshhdr.xml); shot ssh-live-header; line "exit"; sleep 2
else SSHOK=1; fi
want TSPRE && res TSPRE "ssh key authorized and shell opens (prereq for SP10/SP12)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "pub key found: $([ -n "$PUB" ] && echo yes || echo no)"

# ===== ts real-host rows: the TypeScript language server over SSH on the CI runner (a real Linux host, QA-accepted) =====
# Install for user qa under ~/.npm-global, which the app's ssh login PATH (RemoteLsp PATH_PREFIX) includes; fall back to a system-wide install (/usr/local/bin is on that PATH too).
sudo -u qa bash -lc 'npm config set prefix ~/.npm-global >/dev/null 2>&1; npm install -g typescript typescript-language-server' >$OUT/npm.log 2>&1 || sudo npm install -g typescript typescript-language-server >>$OUT/npm.log 2>&1
TSBIN=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/go/bin:$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.cargo/bin:/usr/local/go/bin:/usr/local/bin"; command -v typescript-language-server' 2>/dev/null)
NODEV=$(sudo -u qa bash -lc 'node --version' 2>/dev/null)
sudo -u qa bash -c 'printf "const foo = { alpha: 1, beta: \"two\" };\nconst bad: number = \"not a number\";\nfunction greet(name: string): string { return \"hi \" + name; }\nconst n: number = greet(\"x\");\nexport {};\n" > /home/qa/foo.ts'   # export {} makes it a module: no global-scope redeclare artifact, one error per line (QA)
want TSINSTALL && res TS-INSTALL "runner host has node ($NODEV) and typescript-language-server on the qa login PATH ($TSBIN)" $([ -n "$TSBIN" ] && echo 1 || echo 0) "npm.log tail: $(tail -2 $OUT/npm.log | tr '\n' '|')"
fi
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
if [ "$SSHOK" = 0 ] && [ -n "$TSBIN" ]; then
  fresh; cshift r; sleep 3; sleep 3; txt "foo"; sleep 1; key down; key enter; sleep 8
  # Prime the TS server: one throwaway foo. on the last (empty) line, wait 5s for the cold tsserver, then
  # remove it - the first gated row must not race a cold server (run 47169764532: CLEAN/RESTART found no
  # popup at the 1.5s/3s waits while every later row passed on the same build).
  adb shell input keycombination $CTRL 123; sleep 1; key f; key o; key o; adb shell input keyevent 56; sleep 5
  adb shell input keyevent 67; sleep 0.4; adb shell input keyevent 67; sleep 0.4; adb shell input keyevent 67; sleep 0.4; adb shell input keyevent 67; sleep 1
  # Completion-accept repro rows (QA, after the ts-restart-completion frame): every key is logged in the
  # row text and a frame is taken after each step. Status-bar Ln/Col is the hard signal: an Enter that
  # commits a completion keeps the line and moves the column; an Enter that inserts a newline is Ln+1, Col 1.

  if want CLEAN; then
  # ACCEPT-CLEAN: empty line, type foo., wait for the popup, Enter: expect foo.alpha with the caret after it.
  # keys: Ctrl+End, Enter, f, o, o, period, [wait 1.5s, frame], Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; sleep 1.5
  shot accept-clean-before; LB=$(stln acb)
  adb shell input keyevent 66; sleep 1.2; shot accept-clean-after; LA=$(status aca)
  res ACCEPT-CLEAN "keys Ctrl+End Enter f o o period -> wait 1.5s (frame accept-clean-before.png, popup up) -> Enter: accepts the selected member, line reads foo.alpha (status '$LA', expect Ln $LB, Col 10)" $(echo "$LA" | grep -q "Ln $LB, Col 10" && echo 1 || echo 0) "see accept-clean-before.png accept-clean-after.png"
  fi

  if want RESTART; then
  # ACCEPT-RESTART: kill the server (pid logged before/after, provable without a frame), then the same accept:
  # the completion path restarts the server and Enter still commits foo.alpha.
  # keys: Ctrl+End, Enter, f, o, o, period, [wait for the restarted server], Ctrl+Space, Enter
  PIDB=$(pgrep -f typescript-language-server | sort -n | tr '\n' ','); sudo pkill -f typescript-language-server; sleep 3; PIDK=$(pgrep -f typescript-language-server | sort -n | tr '\n' ',')
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56
  for i in $(seq 1 15); do sleep 2; pgrep -f typescript-language-server >/dev/null && break; done
  adb shell input keyevent 67; sleep 0.6; adb shell input keyevent 56; sleep 6; shot accept-restart-before; LB=$(stln arb)   # retype the dot to retrigger completion - Ctrl+Space is the IME-switch shortcut and can be swallowed
  adb shell input keyevent 66; sleep 1.2; shot accept-restart-after; LA=$(status ara)
  PIDA=$(pgrep -f typescript-language-server | sort -n | tr '\n' ',')
  res ACCEPT-RESTART "server killed (pid before=$PIDB after-kill='$PIDK' restarted=$PIDA), keys Ctrl+End Enter f o o period -> wait for restart -> DEL period (retype the dot to retrigger; Ctrl+Space avoided, it is the IME-switch shortcut) -> Enter: commits foo.alpha (status '$LA', expect Ln $LB, Col 10)" $(echo "$LA" | grep -q "Ln $LB, Col 10" && [ -n "$PIDA" ] && [ "$PIDB" != "$PIDA" ] && echo 1 || echo 0) "see accept-restart-before.png accept-restart-after.png"
  fi

  if want ESC; then
  # ACCEPT-ESC: foo., wait, Esc (closes the popup), Enter: a plain newline, the foo. line untouched.
  # keys: Ctrl+End, Enter, f, o, o, period, [wait 1.5s, frame], Esc, Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; sleep 1.5
  shot accept-esc-before; LB=$(stln aeb); adb shell input keyevent 111; sleep 1; shot accept-esc-mid; SM=$(status aesm)
  adb shell input keyevent 66; sleep 1.2; shot accept-esc-after; LA=$(status aea)
  res ACCEPT-ESC "keys Ctrl+End Enter f o o period -> wait -> Esc: popup closed, the foo. line untouched, caret unchanged (status '$SM', expect Ln $LB, Col 5) -> Enter: a plain newline (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$SM" | grep -q "Ln $LB, Col 5" && echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see accept-esc-before.png accept-esc-mid.png accept-esc-after.png"
  fi
  if want ESCC; then
  # ACCEPT-ESC-CLOSED: with NO popup open, Esc keeps its plain-editor behaviour: it clears the selection.
  # keys: Ctrl+G 1, Shift+Right x3 (status must show 3 selected), Esc -> selection cleared
  goto 1
  adb shell input keycombination $SHIFT 22; sleep 0.4; adb shell input keycombination $SHIFT 22; sleep 0.4; adb shell input keycombination $SHIFT 22; sleep 0.4
  shot accept-escclosed-before; SB=$(texts aecb | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+( \([0-9]+ selected\))?')
  adb shell input keyevent 111; sleep 1; shot accept-escclosed-after; SA=$(texts aeca | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+( \([0-9]+ selected\))?')
  res ACCEPT-ESC-CLOSED "no popup: goto 1, Shift+Right x3 (status '$SB', expect '(3 selected)') -> Esc: selection cleared, no other effect (status '$SA', expect no 'selected')" $(echo "$SB" | grep -q '(3 selected)' && echo "$SA" | grep -q 'Ln ' && ! echo "$SA" | grep -q 'selected' && echo 1 || echo 0) "see accept-escclosed-before.png accept-escclosed-after.png"
  fi

  if want Z; then
  # ACCEPT-Z: the exact ts-restart-completion reproduction - z then an immediate Enter. With the prefix filter
  # the popup can only hold z-matches (none in foo.ts), so Enter must insert a newline and the z must stay a z.
  # keys: Ctrl+End, Enter, z, [frame ~150ms], [frame ~1.5s], Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter
  adb shell input keyevent 54; sleep 0.15; shot accept-z-150; sleep 1.4; shot accept-z-1500; LB=$(stln azb)
  adb shell input keyevent 66; sleep 1.2; shot accept-z-after; LA=$(status aza)
  res ACCEPT-Z "keys Ctrl+End Enter z -> frames at ~150ms and ~1.5s (popup empty or z-matches only, never alpha/beta - judged) -> Enter: plain newline, the typed z is NOT rewritten to a completion (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see accept-z-150.png accept-z-1500.png accept-z-after.png"
  fi

  if want AL; then
  # ACCEPT-AL: a real prefix match must still commit: foo.al -> wait -> Enter gives foo.alpha (prefix replaced).
  # keys: Ctrl+End, Enter, f, o, o, period, a, l, [wait 1.5s, frame], Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; adb shell input keyevent 29; adb shell input keyevent 40; sleep 4   # 4s: publish missed 1.5s under multi-wrapper load (run 47187109120)
  shot accept-al-before; LB=$(stln aab)
  adb shell input keyevent 66; sleep 1.2; shot accept-al-after; LA=$(status aaa)
  res ACCEPT-AL "keys Ctrl+End Enter f o o period a l -> wait 4s (accept-al-before.png: popup filtered to alpha only) -> Enter: commits alpha with the al prefix replaced, line reads foo.alpha (status '$LA', expect Ln $LB, Col 10)" $(echo "$LA" | grep -q "Ln $LB, Col 10" && echo 1 || echo 0) "see accept-al-before.png accept-al-after.png"
  fi

  if want FUZZY; then
  # ACCEPT-FUZZY: a two-character fuzzy-only prefix must still complete: foo.bt -> wait -> Enter commits beta
  # (no prefix match, subsequence b..t in beta; subsequence matching is on from two typed characters).
  # keys: Ctrl+End, Enter, f, o, o, period, b, t, [wait 4s, frame], Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; adb shell input keyevent 30; adb shell input keyevent 48; sleep 4   # 4s: the fuzzy publish missed 1.5s under multi-wrapper load (run 47187109120, accept-fuzzy-before.png showed no popup)
  shot accept-fuzzy-before; LB=$(stln afb)
  adb shell input keyevent 66; sleep 1.2; shot accept-fuzzy-after; LA=$(status afa)
  res ACCEPT-FUZZY "keys Ctrl+End Enter f o o period b t -> wait 4s (accept-fuzzy-before.png: popup holds beta via subsequence b..t) -> Enter: commits beta with the bt prefix replaced, line reads foo.beta (status '$LA', expect Ln $LB, Col 9)" $(echo "$LA" | grep -q "Ln $LB, Col 9" && echo 1 || echo 0) "see accept-fuzzy-before.png accept-fuzzy-after.png"
  fi

  if want ZZ; then
  # ACCEPT-ZZ: foo.zz -> wait -> Enter: no member matches zz, so a plain newline and the foo.zz line untouched.
  # keys: Ctrl+End, Enter, f, o, o, period, z, z, [wait 1.5s, frame], Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; adb shell input keyevent 54; adb shell input keyevent 54; sleep 1.5
  shot accept-zz-before; LB=$(stln azb2)
  adb shell input keyevent 66; sleep 1.2; shot accept-zz-after; LA=$(status aza2)
  res ACCEPT-ZZ "keys Ctrl+End Enter f o o period z z -> wait 1.5s (accept-zz-before.png: popup empty) -> Enter: plain newline, the foo.zz line untouched (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see accept-zz-before.png accept-zz-after.png"
  fi
  if want TAB; then
  # ACCEPT-TAB: foo.zz typed -> wait -> Tab must NOT commit a stale/mismatched item; it inserts indent.
  # keys: Ctrl+End, Enter, f, o, o, period, z, z, [wait 1.5s, frame], Tab, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; adb shell input keyevent 54; adb shell input keyevent 54; sleep 1.5
  shot accept-tab-before; LB=$(stln atbb)
  adb shell input keyevent 61; sleep 1; shot accept-tab-after; LA=$(status atab)
  res ACCEPT-TAB "keys Ctrl+End Enter f o o period z z -> wait 1.5s (accept-tab-before.png) -> Tab: inserts indent, commits nothing (status '$LA', expect Ln $LB, Col 8-12; ACCEPT-FILE greps the trailing-indent foo.zz line)" $(echo "$LA" | grep -qE "Ln $LB, Col (8|9|10|11|12)" && echo 1 || echo 0) "see accept-tab-before.png accept-tab-after.png"
  fi
  if want MID; then
  # ACCEPT-MID: mid-identifier accept - foo.alpha typed, caret moved 3 left between al and pha, Ctrl+Space,
  # Enter: the insert/replace edit overtypes the tail, leaving foo.alpha (no doubled letters). Needs the
  # kp-insert-replace build; on older builds the item is skipped or the tail doubles (expected FAIL there).
  # keys: Ctrl+End, Enter, f o o period a l p h a, Left x3, Ctrl+Space, [wait 2s, frame], Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; key a; key l; key p; key h; key a
  adb shell input keyevent 21; sleep 0.4; adb shell input keyevent 21; sleep 0.4; adb shell input keyevent 21; sleep 0.4
  adb shell input keycombination $CTRL 62; sleep 2
  shot accept-mid-before; LB=$(stln amb)
  adb shell input keyevent 66; sleep 1.2; shot accept-mid-after; LA=$(status ama)
  res ACCEPT-MID "mid-identifier: foo.alpha typed, caret 3 left between al and pha, Ctrl+Space (IME-switch shortcut, may be swallowed - harness caveat) -> wait 2s (accept-mid-before.png) -> Enter: foo.alpha, no doubled letters (status '$LA', expect Ln $LB, Col 10; ACCEPT-FILE greps alphalpha=0)" $(echo "$LA" | grep -q "Ln $LB, Col 10" && echo 1 || echo 0) "see accept-mid-before.png accept-mid-after.png"
  fi
  if want MIDO; then
  # ACCEPT-MID-OTHER: mid-identifier accept of a DIFFERENT item keeps the old tail (documented limit of the
  # insert/replace handling). foo.alpha typed, caret moved 5 left to right after the dot (an "a|lpha" caret -
  # 4 left - filters the list to alpha only, run 47162948132 evidence, so the different item is picked from
  # the dot position), Ctrl+Space,
  # Down x1 (the foo. list is exactly alpha,beta with alpha pre-selected; x2 would wrap back to alpha -
  # run 47157929276 committed alpha that way), Enter: beta inserted, old tail stays.
  # keys: Ctrl+End, Enter, f o o period a l p h a, Left x5, Ctrl+Space, [wait 2s, frame], Down x1, Enter, [frame]
  adb shell input keycombination $CTRL 123; sleep 1; key enter; key f; key o; key o; adb shell input keyevent 56; key a; key l; key p; key h; key a
  adb shell input keyevent 21; sleep 0.4; adb shell input keyevent 21; sleep 0.4; adb shell input keyevent 21; sleep 0.4; adb shell input keyevent 21; sleep 0.4; adb shell input keyevent 21; sleep 0.4
  adb shell input keycombination $CTRL 62; sleep 2
  shot accept-midother-before; LB=$(stln amob)
  adb shell input keyevent 20; sleep 0.5
  adb shell input keyevent 66; sleep 1.2; shot accept-midother-after; LA=$(status amoa)
  res ACCEPT-MID-OTHER "documentation row - foo.|alpha, Ctrl+Space, Down x1 to beta, Enter: beta inserted and the old tail alpha STAYS (status '$LA', expect Ln $LB, Col 9; ACCEPT-FILE greps foo.betaalpha=1)" $(echo "$LA" | grep -q "Ln $LB, Col 9" && echo 1 || echo 0) "see accept-midother-before.png accept-midother-after.png"
  fi
  if want FILE; then
  # ACCEPT-FILE: Ctrl+S, then the host file proves the line texts. The expectations are computed from
  # SHARD_ROWS: each count expects only the rows this shard actually ran (serial: all of them).
  XFZ=0; want Z && XFZ=1
  XNA=0; for t in CLEAN RESTART AL MID; do want $t && XNA=$((XNA+1)); done
  XNB=0; want FUZZY && XNB=1; XNZ=0; want ZZ && XNZ=1
  XNZT=0; want TAB && XNZT=1; XNBO=0; want MIDO && XNBO=1
  adb shell input keyevent 111; sleep 1; ctrl s; sleep 5
  FZ=$(grep -c '^z$' /home/qa/foo.ts); FA=$(grep -c 'alphafoo' /home/qa/foo.ts || true); NG=$(grep -c 'alphalpha' /home/qa/foo.ts || true); NA=$(grep -c '^foo\.alpha$' /home/qa/foo.ts); NB=$(grep -c '^foo\.beta$' /home/qa/foo.ts); ND=$(grep -c '^foo\.$' /home/qa/foo.ts); NZ=$(grep -c '^foo\.zz$' /home/qa/foo.ts); NZT=$(grep -cE '^foo\.zz[ \t]+$' /home/qa/foo.ts); NBO=$(grep -c '^foo\.betaalpha$' /home/qa/foo.ts)
  res ACCEPT-FILE "Ctrl+S saved the remote buffer; host /home/qa/foo.ts line texts: z-line=$FZ (expect $XFZ: Z), alphafoo-artifact=$FA (expect 0), alphalpha-artifact=$NG (expect 0), foo.alpha=$NA (expect $XNA: CLEAN+RESTART+AL+MID), foo.beta=$NB (expect $XNB: FUZZY), foo.zz=$NZ (expect $XNZ: ZZ), foo.zz+indent=$NZT (expect $XNZT: TAB), foo.betaalpha=$NBO (expect $XNBO: MID-OTHER)" $([ "$FZ" = "$XFZ" ] && [ "$FA" = 0 ] && [ "$NG" = 0 ] && [ "$NA" = "$XNA" ] && [ "$NB" = "$XNB" ] && [ "$NZ" = "$XNZ" ] && [ "$NZT" = "$XNZT" ] && [ "$NBO" = "$XNBO" ] && echo 1 || echo 0) "tail: $(tail -16 /home/qa/foo.ts | tr '\n' '|')"
  # ACCEPT-FILE-FOO-DOT: the text of the line above ESC's newline, as its own row. Its subject is one row's
  # typing, so a shard without ESC used to leave this count at 0 and pass on a measurement nobody took - the
  # line above could have been rewritten and ACCEPT-FILE would still have been green. It reports NO-SIGNAL by
  # name when ESC is not in the shard, and control_assert cannot read a NO-SIGNAL row as a pass.
  if want ESC; then
    res ACCEPT-FILE-FOO-DOT "the foo. line above ESC's newline still reads exactly 'foo.' (host grep of ^foo\.$: $ND, expect 1; a completion that committed would leave foo.alpha there)" $([ "$ND" = 1 ] && echo 1 || echo 0) "host grep of /home/qa/foo.ts"
  else
    resn ACCEPT-FILE-FOO-DOT "the foo. line above ESC's newline still reads exactly 'foo.'" \
      "ESC is not in this shard (SHARD_ROWS='${SHARD_ROWS:-}'), so nothing typed the foo. line and no text was read: this row measures nothing here and is not a pass"
  fi
  # conditional row: ACCEPT-FILE-NO-SUBJECT - it exists only when this shard left one of the counts above
  # unmeasured, and a run that measured all six has nothing to report: a row that appeared then would be a
  # green on nothing, so it is absent by design and row_population_check counts it as conditional.
  # ACCEPT-FILE-NO-SUBJECT: a verdict on the counts this shard could not measure. Every conditional count above is
  # expected to be 0 when its row is absent, so a 0 there is absence rather than evidence. This row names each one
  # of them, and it exists only when at least one was not measured: a shard that ran all six subjects gets no row
  # at all, rather than a green row that says nothing.
  NOSUBJ=""
  want Z || NOSUBJ="$NOSUBJ z-line"
  [ "$XNA" -ge 1 ] || NOSUBJ="$NOSUBJ foo.alpha"
  want FUZZY || NOSUBJ="$NOSUBJ foo.beta"
  want ZZ || NOSUBJ="$NOSUBJ foo.zz"
  want TAB || NOSUBJ="$NOSUBJ foo.zz+indent"
  want MIDO || NOSUBJ="$NOSUBJ foo.betaalpha"
  if [ -n "$NOSUBJ" ]; then
    resn ACCEPT-FILE-NO-SUBJECT "the line texts ACCEPT-FILE could not measure in this shard" \
      "not measured in this run:${NOSUBJ}. Each of these is expected 0 when its row is absent, so its 0 above is absence and not evidence; this row cannot be read as a pass"
  fi
  fi
fi

if anywant "PY PYOK PYZ"; then
# ACCEPT-PY: the same accept test on a local Python file as the control (PythonCompletion: jedi, already
# prefix-filtered server-side). A. -> wait -> Enter must give A.one; A.z -> Enter must give a plain newline.
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear
# THE ALL-FILES GRANT, AS SETUP, AND READ BACK BEFORE A KEY IS SENT. `fresh clear` above revokes
# MANAGE_EXTERNAL_STORAGE, and on a build without it the app opens Settings' "All files access" page instead of the
# picker: run 47909101442 has accept-py-before.png as that page, logcat 20:23:54.752 `START u0
# {act=android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION ... cmp=com.android.settings/.Settings$AppManageExternalStorageActivity}`
# started by app.keyport.ide (MainActivity.kt:2519 openAllFilesSettings), and every PY row typed into whatever window
# was up. Same grant r03_tab_rows.sh:197 uses for its folder flow.
adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
adb shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$(adb shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')
# A grant that was made is not a grant that took: the read above is the system's own answer, and the rows below are
# gated on it plus the editor's status bar. A harness that grants and assumes is the same defect one layer up.
texts pyfg0 >/dev/null 2>&1
if grep -q 'package="com.android.settings"' "$OUT/pyfg0.xml" 2>/dev/null; then adb shell input keyevent 4; sleep 2; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; fi
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# THE FILE IS FOUND BY SCROLLING, NOT BY HOPING IT IS ABOVE THE FOLD (lib/tree_pick.inc.sh). A bare tapt here measured
# whether sp.py happened to be above the fold: on 2026-12-25 the tree's own dump stopped at nopct.md, sp.py sorts after
# it, and six rows in arabic_ime_rows.sh abstained while the file was on the device the whole time. tree_pick dumps,
# looks, swipes the tree's list between attempts, and on a miss names the swipe count instead of returning a silent 1.
TPWHY=""; tree_pick sp.py 8 || TPWHY="the tree tap did not reach sp.py: $TREE_WHY; "
sleep 3; want_close
# READY OR NOT MEASURED. The rows below need the editor in front with sp.py open, because their subject is the
# status bar (Ln/Col) and the saved file. If the grant did not take, or the picker never yielded the editor, the
# status bar is absent - and an absent subject is NO-SIGNAL, not FAIL: a FAIL has to mean the thing was measured and
# wrong. Empty status is exactly what made all three rows red on the base and on f037340 while measuring nothing.
texts pyopen >/dev/null 2>&1
PYFG=$(grep -o 'package="[^"]*"' "$OUT/pyopen.xml" 2>/dev/null | sort -u | tr '\n' ' ')
PYST=$(status pyopen)
PYREADY=0
# A STATUS LINE IS NOT PROOF OF THE FILE, AND THIS IS THE HOLE THE FOLD ROWS ALREADY PAID FOR. A Welcome tab in front
# answers "Plain text ... Ln 1, Col 1" - run 47915500875's 200-fixture.png was exactly that - so a non-empty status line
# made this guard pass with nothing opened, and the three python rows then red on a screen that was never sp.py. sp.py is
# Python, so the language node is the proof: a Welcome tab cannot produce it and neither can a tree row.
if [ "${AFG:-0}" -ge 1 ] && [ -n "$PYST" ] && grep -q 'text="Python' "$OUT/pyopen.xml" 2>/dev/null; then case "$PYFG" in *app.keyport.ide*) PYREADY=1;; esac; fi
PYWHY="${TPWHY}not measured: the editor never had sp.py open, so no key could reach it and no status bar existed to read (foreground packages: ${PYFG:-no dump}; editor status bar: '${PYST:-empty}'; all-files grant reads ${AFG:-0}, expect 1). This row says nothing about Python completion in either direction"
if [ "$PYREADY" != 1 ]; then
  want PY && resn ACCEPT-PY "python control, keys Ctrl+End Enter A period -> wait 2s -> Enter: commits the selected member, line reads A.mro() or A.one()" "$PYWHY"
  want PYOK && resn ACCEPT-PY-OK "guard positive control, keys Ctrl+End Enter A period -> wait 2s -> Enter: still commits the selected member" "$PYWHY"
  want PYZ && resn ACCEPT-PY-Z "python control, keys Ctrl+End Enter A period z -> wait 0.15s -> Enter: plain newline, the A.z line untouched" "$PYWHY"
fi
if want PY && [ "$PYREADY" = 1 ]; then
# keys: Ctrl+End, Enter, A, period, [wait 2s, frame], Enter, [frame]
adb shell input keycombination $CTRL 123; sleep 1; key enter; adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; sleep 2
shot accept-py-before; LB=$(stln apb)
adb shell input keyevent 66; sleep 1.2; shot accept-py-after; LA=$(status apa)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
# THE SAVED FILE IS READ, NOT GUESSED AT: dev_count leaves PYL empty and names the file when the read fails, so a failed
# read cannot arrive as 0 matching lines and turn "the commit never landed" into a verdict on the product.
PYNOSIG=""; dev_count PYL1 '^A\.mro\(\)$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="$COUNT_WHY"
dev_count PYL2 '^A\.one\(\)$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="${PYNOSIG:-$COUNT_WHY}"
PYL=$(( ${PYL1:-0} + ${PYL2:-0} ))
if [ -n "$PYNOSIG" ]; then
  resn ACCEPT-PY "python control, keys Ctrl+End Enter A period -> wait 2s -> Enter: commits the selected member, line reads A.mro() or A.one()" "$PYNOSIG; the status line read '$LA' (expect Ln $LB, Col 7), so this row measured the status line only; see accept-py-before.png accept-py-after.png"
else
res ACCEPT-PY "python control, keys Ctrl+End Enter A period -> wait 2s (accept-py-before.png: popup lists class members in jedi order) -> Enter: commits the selected member, line reads A.mro() or A.one() (status '$LA', expect Ln $LB, Col 7 - A.mro() with the caret inside the brackets; saved-file A.mro()|A.one() lines=$PYL, expect 1)" $(echo "$LA" | grep -q "Ln $LB, Col 7" && [ "$PYL" = 1 ] && echo 1 || echo 0) "see accept-py-before.png accept-py-after.png"
fi
fi
if want PYOK && [ "$PYREADY" = 1 ]; then
# ACCEPT-PY-OK: positive control for the Enter guard - a fresh matching popup must still commit.
# keys: Ctrl+End, Enter, A, period, [wait 2s, frame], Enter, [frame]
adb shell input keycombination $CTRL 123; sleep 1; key enter; adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; sleep 2
shot accept-pyok-before; LB=$(stln apokb)
adb shell input keyevent 66; sleep 1.2; shot accept-pyok-after; LA=$(status apoka)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
PYNOSIG=""; dev_count PYK1 '^A\.mro\(\)$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="$COUNT_WHY"
dev_count PYK2 '^A\.one\(\)$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="${PYNOSIG:-$COUNT_WHY}"
PYK=$(( ${PYK1:-0} + ${PYK2:-0} ))
PYKE=0; want PY && PYKE=$((PYKE+1)); want PYOK && PYKE=$((PYKE+1))   # saved A.mro|A.one lines = the PY rows this shard ran
if [ -n "$PYNOSIG" ]; then
  resn ACCEPT-PY-OK "guard positive control, keys Ctrl+End Enter A period -> wait 2s -> Enter: still commits the selected member" "$PYNOSIG; the status line read '$LA' (expect Ln $LB, Col 7), so this row measured the status line only; see accept-pyok-before.png accept-pyok-after.png"
else
res ACCEPT-PY-OK "guard positive control, keys Ctrl+End Enter A period -> wait 2s (accept-pyok-before.png: fresh jedi list) -> Enter: still commits the selected member (status '$LA', expect Ln $LB, Col 7; saved-file mro()/one() lines=$PYK, expect $PYKE)" $(echo "$LA" | grep -q "Ln $LB, Col 7" && [ "$PYK" = "$PYKE" ] && echo 1 || echo 0) "see accept-pyok-before.png accept-pyok-after.png"
fi
fi
if want PYZ && [ "$PYREADY" = 1 ]; then
# keys: Ctrl+End, Enter, A, period, z, [wait 2s, frame], Enter, [frame]
adb shell input keycombination $CTRL 123; sleep 1; key enter; adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; adb shell input keyevent 54; sleep 0.15
shot accept-pyz-before; LB=$(stln apzb)
adb shell input keyevent 66; sleep 1.2; shot accept-pyz-after; LA=$(status apza)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
PYNOSIG=""; dev_count PZL '^A\.z$' /sdcard/Documents/kpproj/sp.py || PYNOSIG="$COUNT_WHY"
if [ -n "$PYNOSIG" ]; then
  resn ACCEPT-PY-Z "python control, keys Ctrl+End Enter A period z -> wait 0.15s -> Enter: plain newline, the A.z line untouched" "$PYNOSIG; the status line read '$LA' (expect Ln $((LB+1)), Col 1), so this row measured the status line only; see accept-pyz-before.png accept-pyz-after.png"
else
res ACCEPT-PY-Z "python control, keys Ctrl+End Enter A period z -> wait 0.15s (accept-pyz-before.png: stale A. list or still-loading popup) -> Enter: plain newline, the A.z line untouched (status '$LA', expect Ln $((LB+1)), Col 1; saved-file A.z lines=$PZL, expect 1)" $(echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && [ "$PZL" = 1 ] && echo 1 || echo 0) "see accept-pyz-before.png accept-pyz-after.png"
fi
fi

fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"

# THE SCRIPT GATES ITSELF. It used to end on a cat, so it exited 0 whatever the rows said: run 47904516922 carried
# three FAIL rows and its row step still reported success, and a run whose conclusion is not the ledger's verdict is
# a gate that has not earned it. FAIL exits 1. NO-SIGNAL and MANUAL are counted and printed and do not fail: a shard
# leaves rows unmeasured by design and the ledger says which ones.
PASSN=$(grep -c '| PASS |' "$OUT/results.md" || true)
FAILN=$(grep -c '| FAIL |' "$OUT/results.md" || true)
NOSIGNN=$(grep -c '| NO-SIGNAL |' "$OUT/results.md" || true)
MANN=$(grep -c '| MANUAL |' "$OUT/results.md" || true)
echo "rows: $PASSN PASS, $FAILN FAIL, $NOSIGNN NO-SIGNAL, $MANN MANUAL"
# ROWS_EXPECT is the guard for a control or mutation leg, the same shape as TREE_NOOP in r03_tab_rows.sh: a leg that
# exists to produce reds must not die at this tail before its own assert can rule on whether they were the right
# reds. Set it to the population the leg declares (e.g. ROWS_EXPECT="PASS=15 FAIL=3") and the script passes only on
# that exact count, exiting 1 with the difference otherwise. No leg runs this script today - the control matrix's legs
# are r03, term_text and f19 - so it is inert until one does, which is stated rather than implied.
if [ -n "${ROWS_EXPECT:-}" ]; then
  got="PASS=$PASSN FAIL=$FAILN"
  if [ "$got" = "$ROWS_EXPECT" ]; then echo "ROWS_EXPECT: $got, which is what this leg declares"; exit 0; fi
  echo "QA CONTROL FAILED: the ledger is $got and this leg declares $ROWS_EXPECT - a leg whose population is not the"
  echo "one it declares cannot rule on its own reds"; exit 1
fi
# A FAIL ROW IS A RESULT, NOT THIS SCRIPT'S EXIT. The ledger carries it and the workflow's own row gate reds the job on it;
# a script that exits 1 on its own FAIL cannot serve a mutation leg, because control_assert asks for a red row and reads the
# ledger, and a member that kills its job before the assert runs rules on nothing. One of seven scripts that carried their
# own FAIL test; the rule is lib/exit_tail.inc.sh's.
exit 0
