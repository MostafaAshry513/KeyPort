#!/usr/bin/env bash
# KeyPort QA driver v4.7b (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (a UI dump through the shared helper:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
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
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
calt(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $ALT "$k"; sleep 1; }
alt(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $ALT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# The one dump helper: tools/qa/lib/dump.inc.sh. It cannot return a screen older than the call - run 47727565939
# measured the old helper handing r16r.xml the pre-kill image byte for byte (md5 68b5be9d...) - and a failed dump now
# prints nothing and returns non-zero, so a row reports NO-SIGNAL with dump_reason instead of reading a stale screen.
. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
# The harness rows. A leg that cannot boot an emulator or start the app measures the host, not the build, and without
# a row saying so the failure arrives as app rows quietly missing from the table - which a count expectation reports
# as a shortfall. Each ENV row is MANUAL with PRECONDITION: in the evidence; the exit tail turns that into exit 2 and
# control_assert refuses to count any row on a table that carries one. This is the one script wired for ENV-APP: the
# status line it waits for is this script's own ("Ln N, Col"), so the check cannot be shared.
. "$(cd "$(dirname "$0")" && pwd)/lib/env_precondition.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_node(): the terminal pane's own screen, quote-aware, and which attribute it came from
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
# ===== Reading the status line =====
# The status line is where the app says which charset the buffer is in, and unlike a Toast it is in the accessibility
# tree (PureLogic.kt:141-143: "unlike a toast it stays long enough to be read and is in the accessibility tree").
# Observed on a device in artifact 16015458655 (run 47717840470, plain leg): the same line reads
# "Plain text   Ln 4, Col 1   UTF-8  LF   darcula" in e19p.xml and "UTF-8  CRLF" in e19t.xml, so the field does reach
# the dump. The same artifact holds ten dumps and zero occurrences of "Line endings": the toast the old row counted
# never reaches it on any build, which is why a row asserting the absence of that toast was satisfied by the very
# defect it was written to catch.
#
# Same shape as f19_pair.inc.sh's EOLSTATUS (kp-f19-control-r2, 3ac5b814f), which reads the ending out of this line:
# the label and the ending are two captures of one match, never one literal string. EncodingTools.label
# (EncodingTools.kt:165) renders charset.uppercase() with WINDOWS-1252 spelled CP1252, then " BOM" when the file has
# one, then TWO spaces, then the ending - so "CP1252  CRLF" has two spaces and "UTF-16LE BOM  CRLF" has one before
# BOM and two after. A single-space pattern misses CP1252; a label-then-ending literal misses the BOM form.
# "NONE|NONE" for a dump with no status line, so an editor that never came back reads NO-SIGNAL rather than passing
# on a value nobody read.
# The token between the position and the charset is NOT always the charset: a remote tab's line reads
# "Ln 3, Col 3   remote   CP1252  CRLF" (artifact from run 47718816412, the first R-ENC pass), so the pattern
# allows a bounded gap there instead of requiring the label to follow "Col N" directly. Written the direct way it
# returned NONE on every remote dump - the exact case this row exists for - and read as NO-SIGNAL, not as a bug.
HERE=$(cd "$(dirname "$0")" && pwd)
ENCSTATUS() { python3 - "$1" <<'PYE'
import re,sys
try: d=open(sys.argv[1],errors='replace').read()
except OSError: print('NONE|NONE'); raise SystemExit
m=re.search(r'Ln \d+, Col \d+[^"<]{0,80}?([A-Za-z0-9-]+(?: BOM)?)\s+(CRLF|LF|CR)\s', d)
print('%s|%s' % (m.group(1), m.group(2)) if m else 'NONE|NONE')
PYE
}
# The byte measurement, in one file with its own self-test (10 cases, two of them the defect itself), so a green here
# means the measurement would have caught the bug. Exit 0 bytes as expected, 1 not, 2 could not read (a precondition).
measure() { python3 "$HERE/hotenc_bytes.py" --file "$1" --marker "$2" --expect "$3" 2>&1; }

alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  # A row that could not read its screen has no reading of the feature: dump.inc.sh records the last dump's outcome, and
  # counting zero nodes off an empty file is not the product's answer (run 48167159951: the dumper died walking a 2 MB
  # text node and rows reported "app not running" over a live app).
  local dn why; dn=$(dump_last_name); why=$(dump_last_reason)
  if ! dump_last_ok; then
    resn "$1" "$2" "the dump this row judges with ($dn) failed: $why; the screen was never read, so this row has no reading of the feature"
    dump_last_consume; return
  fi
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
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
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Same rule as res() above: a MANUAL row citing a file this run never
  # wrote is a promise about an artifact nothing opened, so it abstains instead and keeps its own measurement in the cell.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
resn() { # id feature evidence : PRECONDITION. The row ran and could not reach the feature; never a PASS, never a FAIL on the feature.
  # A failed pidof is a death certificate only when the screen was readable; with the dump failing too, the app's state is unknown.
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || { dump_last_ok && r=FAIL; }; crashed "${ROWLOG:-}" && r=FAIL; fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "${3:+$3; }picker $(picker_cell)"
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close
}
# The anchor that cannot come from a screen: the process id AND the process start time from /proc/<pid>/stat field 22.
# The pair, not the pid alone, so an OS that recycles the number cannot produce the same anchor twice. starttime is
# field 22 of the whole line; the comm field can hold spaces and parentheses, so the line is cut at the last ')' and
# field 20 of what remains is starttime.
pid_now() { adb shell pidof $PKG 2>/dev/null | tr -d '\r' | head -1; }
proc_start() { local p; p=$(pid_now); [ -z "$p" ] && return; adb shell "cat /proc/$p/stat 2>/dev/null" | tr -d '\r' | sed 's/.*) //' | awk '{print $20}'; }
proc_anchor() { local p q; p=$(pid_now); q=$(proc_start); echo "pid=${p:-none} start=${q:-none}"; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }

# Before the APK: is there a device at all, and can a host sshd be reached? A dead adb or a missing sshd is not a
# product finding, and the install row below would be the first to say so - as a FAIL on the build.
env_precondition kvm adb sshd || { kill $LCPID 2>/dev/null; exit 2; }
adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
# And after it: does the app come up? Every row below reads the editor through a dump, so an app that never prints its
# status line has not measured anything.
env_precondition app:$PKG:texts || { kill $LCPID 2>/dev/null; exit 2; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  # The coordinates this taps come from the shared helper: a bare dump here can return the screen from before the last
  # action, and a tap on those coordinates is an action aimed at a screen that is no longer there.
  dump "$1" >/dev/null || return 1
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
# A cleared start shows the welcome overlay ABOVE a live editor, so the status line behind it can read true while a
# modal covers the screen the user is looking at - the assertion is right and the observation is of a screen nobody can
# use. Every row that asserts on a dump takes this precondition first. It duplicates the shared helper's modal guard
# until that helper is in this branch; when it lands, delete this function and its calls.
# Returns 0 when no overlay is in the dump, 1 when one is - and 1 is a PRECONDITION, not a property result: an overlay
# that will not close and a broken property are different findings, and a row that reports the second when the first is
# true sends the next reader to the wrong file. Callers gate their assertion on the return code and paste
# OVERLAY_UP into the evidence column, so a failure names the overlay instead of the feature.
OVERLAY_UP="PRECONDITION NOT ESTABLISHED: the welcome overlay did not close after 3 taps, nothing below was measured"
dismiss_welcome() { # $1 = dump name; prints nothing on stdout (the exit code is the answer)
  local n=0
  texts "$1" >/dev/null
  while grep -q "Don.t show this again" "$OUT/$1.xml"; do
    [ $n -ge 3 ] && { echo "  $OVERLAY_UP (dump $1)" >&2; return 1; }
    tapt "${1}_w$n" "Don.t show this again" || { echo "  overlay tap failed (dump $1)" >&2; return 1; }
    sleep 2; n=$((n+1)); texts "$1" >/dev/null
  done
  return 0
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/safpick.inc.sh"   # the picker scroll: the list's own bounds and movement, not a coordinate and a count
. "$(dirname "$0")/lib/editor_point.inc.sh"   # the editor tap point, read from the dump instead of 400 700 / 540 1200
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
SAF_WHY=
saf_open() { # name  (file must already be in /sdcard/Download); v4.6: kills a stale picker, scrolls the picker to find the file
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  adb shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
# THE SCROLL IS THE LIST'S OWN BOUNDS AND THE LIST'S OWN MOVEMENT, NOT A COORDINATE AND A COUNT.
# `input swipe 400 1300 400 500` up to five times is a point in a 1080x2400 screen and an assumed depth: on a shorter
# screen the list was still showing rows when the loop gave up, and on any other width the swipe started outside the
# list. lib/safpick.inc.sh swipes a distance across the list's own bounds, stops when the row appears or when two
# successive dumps carry the same labels (a list that ended), and keeps the two failures apart: a list that ENDED is a
# NO-SIGNAL naming the rows it last showed, a list still moving when the bound ran out says it was still moving.
# The fallback below is KEPT, and it is why this was not converted blind: the picker can open on Recents or on another
# root, and scrolling that listing to its end never shows a Download file. The taps go back to Downloads and the same
# bounded scroll runs again from the top of that listing.
  SAF_WHY=
  if ! picker_scroll_to "$1"; then
    SAF_WHY="$PICKER_WHY"
    tapt "saf_$1_b" 'Show roots|Open drawer|Navigate up'; tapt "saf_$1_c" '^Download$'; sleep 2
    if picker_scroll_to "$1"; then SAF_WHY=; else SAF_WHY="$SAF_WHY; after switching to Downloads: $PICKER_WHY"; fi
  fi
  [ -n "$SAF_WHY" ] && echo "  SAF-PICKER NO-SIGNAL: $SAF_WHY" >&2
  sleep ${2:-4}
}
CE() { local k; k=$(keycode_checked end) || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }   # Ctrl+End
SSH_PRE=
setup_ssh() { # regenerate the key (earlier steps wipe app data), authorize it, open a first ssh session so the app saves the target
  # Three preconditions, each with its own name, because they send a reader to three different places: the screen could
  # not be read at all, the welcome overlay was in the way, or no terminal was ever reached. Run 47729342211 typed the
  # ssh command into the welcome screen because none of them was checked, and the row below then reported "the ssh
  # session did not open" as if the app had refused a connection it was never asked for.
  SSH_PRE=
  fresh; markl; ctrl j; sleep 3
  if ! dump ssh0 >/dev/null; then
    SSH_PRE="no dump after the clear, so the screen was never read ($(dump_reason))"; return 1
  fi
  if grep -q "Don.t show this again" "$OUT/ssh0.xml"; then
    dismiss_welcome ssh0 || { SSH_PRE="the welcome overlay was up after the clear and did not close after 3 taps, so nothing was typed into a terminal"; return 1; }
    dump ssh0 >/dev/null || { SSH_PRE="no dump after the overlay closed ($(dump_reason))"; return 1; }
  fi
  if ! logwait_new "term: shell started" 20; then
    SSH_PRE="no terminal: Ctrl+J never started a shell within 20s (no 'term: shell started' line), so the ssh command had nowhere to go"
    return 1
  fi
  sshkey_authorize; PUB="$SSHKEY_PUB"
  if [ -z "$PUB" ]; then
    SSH_PRE="$SSHKEY_WHY"; [ -n "$SSH_PRE" ] || SSH_PRE="no key: the terminal never produced the app's ssh key"; return 1
  fi
  # THE KEY STEP CHANGES WHERE THE FOCUS IS, SO THE PANEL IS READ AGAIN BEFORE ANYTHING IS TYPED. sshkey_authorize's
  # route A ends with ensure_hidden - the palette command opens the terminal panel and every other call site wants it
  # closed again - so on a build where the key already exists, or where the palette route produced it, this row typed
  # the ssh command into the editor. Run 50790883763 is exactly that, read off the screen: "the ssh command is on screen
  # but not in the terminal pane". The panel is brought back up and the pane is confirmed in a dump before the typing,
  # so the row no longer depends on a lib's side effect staying out of its way.
  # HIDDEN THEN SHOWN, NOT JUST "SHOWN". A panel that is already up can still be up WITHOUT the keyboard focus - the
  # palette command leaves it up and the editor focused - and ensure_panel alone would then see it up and press nothing,
  # leaving the same failure in place. The cycle below puts the panel through a hide and a show, which is the one route
  # that ends with the terminal focused whatever state it started in.
  ensure_hidden ssh-term-h 3 || SSH_PRE="$SSH_PRE; the terminal panel could not be hidden before re-focusing it"
  ensure_panel ssh-term 3 || { SSH_PRE="the terminal panel could not be brought back up after the key step, so the ssh command was not typed"; return 1; }
  sleep 1
  if ! dump ssh0b >/dev/null; then
    SSH_PRE="no dump after bringing the terminal back up ($(dump_reason)), so this row cannot say whether the pane is there"; return 1
  fi
  grep -q 'app.keyport.ide.TerminalPane' "$OUT/ssh0b.xml" || {
    SSH_PRE="the terminal pane is not on screen after the key step (ssh0b.xml), so the ssh command had nowhere to go"; return 1; }
  markl; line "ssh qa@10.0.2.2"
  # WHERE THE TEXT LANDED IS READ OFF THE SCREEN, NOT INFERRED FROM A MISSING LOG LINE. The old cell said "it was typed
  # into something that is not a terminal" whenever 'ssh: connecting' never appeared - an inference that cannot tell a
  # terminal which never got the text from an editor that took it, and run 5078's control leg read that sentence as the
  # cause of two NO-SIGNAL rows. The terminal pane publishes its screen, so the row dumps once after the typing and asks
  # which surface holds the command before it waits on the log: in the pane, elsewhere on screen, or nowhere.
  if ! dump ssh1 >/dev/null; then
    SSH_PRE="no dump after typing the ssh command ($(dump_reason)), so this row cannot say where the text went"
    shot 49-ssh2; return 1
  fi
  PANE1=$(text_attrs_node "$OUT/ssh1.xml" app.keyport.ide.TerminalPane "$OUT/ssh1.termattr")
  if ! printf '%s\n' "$PANE1" | grep -q 'qa@10\.0\.2\.2'; then
    if grep -q 'qa@10\.0\.2\.2' "$OUT/ssh1.xml"; then
      SSH_PRE="the ssh command is on screen but not in the terminal pane (ssh1.xml, ssh1.termattr): it landed in another surface, so no ssh was ever asked for"
    else
      SSH_PRE="the ssh command is on no surface in ssh1.xml - not in the terminal pane and not elsewhere - so the typing was swallowed and no ssh was asked for"
    fi
    shot 49-ssh2; return 1
  fi
  if ! logwait_new "KeyPort : ssh: shell open" 30; then
    if tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q 'ssh: connecting'; then
      SSH_PRE="the ssh command reached the app but the session did not open within 30s (ssh: connecting is there, no shell open)"
    else
      SSH_PRE="the ssh command is in the terminal pane (ssh1.xml) and the app logged no 'ssh: connecting' within 30s, so the command was delivered and no attempt was logged"
    fi
    shot 49-ssh2; return 1
  fi
  shot 49-ssh2; line "exit"; sleep 2; return 0
}
# ===== R-ENC: the charset of a REMOTE tab survives a restart =====
# The defect this proves: the hot-exit rebuild set a restored doc's charset to UTF-8 from the stored line ending
# alone, so a windows-1252 file on the server came back as UTF-8 and was uploaded with a plain "Uploaded" and no
# warning. The fix stores the charset (Persist.Meta.enc) and restores it through HotStore.restoredEncoding.
#
# Two assertions in this block, and each one is needed: the typed marker proves the upload happened at all, and
# the bytes prove what the server actually received - a UTF-8 save writes c3 a9 where the file had one e9. A save
# that never happened would satisfy the bytes by itself, which is why the marker comes first. The third
# assertion, which charset the restored tab came back with, is R-ENC-STATUS below and reads the status line:
# it used to grep the dump for the upload toast, which is not in the accessibility tree, so it read 0 on
# every build including the defect it was written for.
sudo -u qa bash -c 'printf "caf\351\r\nline2\r\n" > /home/qa/cp.txt'
sudo chown qa:qa /home/qa/cp.txt
PRE=$(sudo python3 -c "d=open('/home/qa/cp.txt','rb').read(); print('e9' if b'\xe9' in d else 'no-e9', 'c3a9' if b'\xc3\xa9' in d else 'no-c3a9')")
setup_ssh; SSHRC=$?
fresh; cshift r; sleep 3; sleep 3; txt "cp"; sleep 1; key down; key enter; sleep 4; shot r0-sftp-open
R0=$(texts r0 >/dev/null; grep -c 'cp.txt' "$OUT/r0.xml")
ENC0S=$(ENCSTATUS "$OUT/r0.xml"); ENC0L=${ENC0S%%|*}
if [ "$SSHRC" != 0 ]; then
  resn R-ENC "not reached: ${SSH_PRE:-the ssh session did not open}, so there is no SFTP target" "see 49-ssh2.png r0-sftp-open.png"
elif [ "$R0" -lt 1 ]; then
  resn R-ENC "not reached: the SFTP palette did not open cp.txt (cp.txt nodes: $R0)" "see r0-sftp-open.png"
elif [ "$ENC0L" != "CP1252" ]; then
  resn R-ENC "not reached: the opened tab's status line does not name CP1252 (read '$ENC0S'), so this run is not testing a windows-1252 file" "see r0-sftp-open.png"
else
  tap_editor re1 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; CE; txt "zz"; sleep 1
  dump_row R-ENC
  shot r1-before-restart; texts r1 >/dev/null
  TYPED=$(grep -c 'zz' "$OUT/r1.xml")
  # Restart WITHOUT clearing data: prefs and the hot store are what restore reads.
  PIDB=$(proc_anchor)
  markl
  adb shell am force-stop $PKG; sleep 2
  adb shell am start -n $PKG/.MainActivity >/dev/null
  RS=0; for i in $(seq 1 30); do sleep 1; texts r2 >/dev/null; grep -qE 'Ln [0-9]+, Col' "$OUT/r2.xml" && { RS=1; break; }; done
  sleep 2; shot r2-after-restart
  BACK=$(grep -c 'zz' "$OUT/r2.xml")
  # The precondition comes from two facts that cannot exist before the restart: the process was replaced (pid plus
  # start time), and the restore logged the branch it took. The dump is not asked to prove the restart happened.
  PIDA=$(proc_anchor)
  RESTORED=$(tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -c 'restore branch=hot-only-remote')
  PIDOK=0; case "$PIDB" in *none*) : ;; *) [ "$PIDB" != "$PIDA" ] && PIDOK=1 ;; esac
  ANCHOR="process before the kill [$PIDB] after the restart [$PIDA]; remote restore log lines after the restart: $RESTORED"
  if [ "$TYPED" -lt 1 ]; then
    resn R-ENC "not reached: the typed marker is not in the editor dump before the restart (nodes: $TYPED)" "see r1-before-restart.png"
  elif [ "$RS" = 0 ]; then
    resn R-ENC "not reached: the app did not come back to an editor after the restart" "see r2-after-restart.png"
  elif [ "$PIDOK" != 1 ]; then
    resn R-ENC "not reached: the app process was not replaced by the restart, so nothing below was measured after it ($ANCHOR)" "see r2-after-restart.png"
  elif [ "$RESTORED" -lt 1 ]; then
    resn R-ENC "not reached: the restore never logged the remote branch, so the remote tab was not shown to have been restored ($ANCHOR)" "see r2-after-restart.png"
  else
    tap_editor re2 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; ctrl s; sleep 6; shot r3-after-save; texts r3 >/dev/null
    POST=$(sudo python3 -c "d=open('/home/qa/cp.txt','rb').read(); print(d.count(b'\xc3\xa9'), d.count(b'\xe9'), b'zz' in d)")
    ZZN=$(echo "$POST" | awk '{print $3}')
    C3A9=$(echo "$POST" | awk '{print $1}')
    E9=$(echo "$POST" | awk '{print $2}')
    if [ "$ZZN" != "True" ]; then
      resn R-ENC "not reached: the upload did not reach the server (no 'zz' in /home/qa/cp.txt after Ctrl+S; the save returned early)" "server bytes: $POST"
    else
      res R-ENC "after a restart the restored remote tab saves with its own charset: marker on the server and one e9 rather than c3 a9 (before: $PRE; after: c3a9=$C3A9 e9=$E9 marker=$ZZN)" $([ "$C3A9" = 0 ] && [ "$E9" -ge 1 ] && echo 1 || echo 0) "r2-after-restart.png r3-after-save.png; server bytes: $POST; $ANCHOR"
    fi
  fi
fi

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
### before the R-ENC-16LE section below. It reads the r2 dump that block already took, and touches nothing in it.
# ===== R-ENC-STATUS: the charset the restored tab came back with, read off the status line. =====
# Its own assertion, not a term inside the save sequence: this is the one that reds on a1aca7c^ with no device save
# and no server bytes. Before a1aca7c both restore sites built EncodingInfo("UTF-8", false, le, ...)
# (MainActivity.kt:4639 and :4651 at that commit), so the label here read UTF-8 for a windows-1252 file; after the
# fix the same line names the stored charset. RS is set by the block above only when the app came back to an editor,
# so a restart that never happened is a precondition here, not a failed assertion.
ENCR=$(ENCSTATUS "$OUT/r2.xml"); ENCR_L=${ENCR%%|*}; ENCR_E=${ENCR##*|}
if [ "${RS:-0}" != 1 ]; then
  resn R-ENC-STATUS "not reached: the app did not come back to an editor after the restart (see R-ENC), so no status line was read" "r2-after-restart.png"
elif [ "$ENCR_L" = NONE ]; then
  resn R-ENC-STATUS "the restart dump carries no status line, so the charset on screen was not read" "r2-after-restart.png"
else
  res R-ENC-STATUS "after the restart the restored tab's status line reads exactly 'CP1252  CRLF' (label '$ENCR_L', ending '$ENCR_E'); the same run read '$ENC0S' before the restart, so this is a reading taken after the restart, not an image of the one before it" $([ "$ENCR_L" = "CP1252" ] && [ "$ENCR_E" = "CRLF" ] && echo 1 || echo 0) "status line after the restart: $ENCR; before the restart: $ENC0S; ${ANCHOR:-anchor not recorded}; r2-after-restart.png"
fi

# ===== R-ENC-16LE-FILE-GONE: a hot-exit tab whose file is gone keeps its charset AND its BOM =====
# This replaces the single R-ENC-16LE-RESTORE / -STATUS / -BYTES row, which claimed "the unavailable-file branch ran"
# from the presence of the typed marker. The marker is in the tab whichever branch restored it, so that claim was
# satisfied by both branches and certified neither. Run 47726499584 measured it: the restore logged its branch, and
# the marker alone could not have told anyone which one it was.
#
# The discriminator is the app's own log line, `restore branch=hot-only` (MainActivity's restoreSession, one line per
# entry, branch name only), read out of the logcat this harness already collects. A run where the restore took the
# reopen branch is a FAIL here, not a pass with a stale explanation.
#
# The charset/BOM verdict comes from the BYTES the save wrote, not from the status line: run 47726499584 showed the
# label reading "UTF-16LE BOM" while the writer was handed bom=false at the same moment, so the label is not evidence
# of what a save produces. The label is recorded as evidence text only.
LOCAL16=renc16.txt
python3 - "$LOCAL16" <<'PYF' > /tmp/renc16.bin
import sys
sys.stdout.buffer.write("first line\r\nR16 marker line\r\n".encode("utf-16"))
PYF
adb push /tmp/renc16.bin "/sdcard/Download/$LOCAL16" >/dev/null 2>&1
adb exec-out cat "/sdcard/Download/$LOCAL16" > "$OUT/renc16-before.bin" 2>/dev/null
FIXM=$(measure "$OUT/renc16-before.bin" "R16 marker line" utf16le); FIXRC=$?
if [ "$FIXRC" != 0 ]; then
  resn R-ENC-16LE-OPEN "not reached: the pushed fixture is not a UTF-16LE file with a BOM holding the marker ($FIXM)" "renc16-before.bin"
  R16=0
else
  saf_open "$LOCAL16" 4
  dump_row R-ENC-16LE-OPEN
  shot r16-open; texts r16 >/dev/null
  R16TXT=$(grep -c 'R16 marker line' "$OUT/r16.xml")
  ENC16O=$(ENCSTATUS "$OUT/r16.xml"); O16L=${ENC16O%%|*}; O16E=${ENC16O##*|}
  if [ "$R16TXT" -lt 1 ]; then
    resn R-ENC-16LE-OPEN "the picker did not open $LOCAL16 with its text in the dump (nodes: $R16TXT)" "r16-open.png"
    R16=0
  elif [ "$O16L" != "UTF-16LE BOM" ]; then
    resn R-ENC-16LE-OPEN "the opened tab's status line does not name UTF-16LE BOM (read '$ENC16O'), so this run is not testing a UTF-16LE tab" "r16-open.png"
    R16=0
  else
    res R-ENC-16LE-OPEN "a UTF-16LE file opens through the picker as a tab whose status line says UTF-16LE BOM (the row's subject is reachable)" 1 "status line: $ENC16O"
    R16=1
  fi
fi
if [ "$R16" = 1 ]; then
  # Type the marker and PROVE it is in the buffer: hot exit does not store a clean local file, so a marker that never
  # landed means the restore under test never had anything to restore (run 47719812832 measured exactly that).
  tap_editor re3 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; CE; txt "ZMrenc16"; sleep 7
  dump_row R-ENC-16LE-FILE-GONE
  texts r16pre >/dev/null; R16TYPED=$(grep -c 'ZMrenc16' "$OUT/r16pre.xml")
  if [ "$R16TYPED" -lt 1 ]; then
    tap_editor re4 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; txt "ZMrenc16"; sleep 7
    texts r16pre >/dev/null; R16TYPED=$(grep -c 'ZMrenc16' "$OUT/r16pre.xml")
  fi
  # Deleting the file is what puts the restore on the unavailable-file branch, so it is proven, not assumed.
  adb shell rm -f "/sdcard/Download/$LOCAL16"
  R16GONE=$(adb shell "[ -e /sdcard/Download/$LOCAL16 ] && echo present || echo gone" | tr -d '\r')
  PIDB16=$(proc_anchor)
  markl
  adb shell am force-stop $PKG; sleep 2
  adb shell am start -n $PKG/.MainActivity >/dev/null
  RS16=0; for i in $(seq 1 30); do sleep 1; texts r16r >/dev/null; grep -qE 'Ln [0-9]+, Col' "$OUT/r16r.xml" && { RS16=1; break; }; done
  sleep 2; shot r16-after-restart
  R16MARK=$(grep -c 'ZMrenc16' "$OUT/r16r.xml")
  R16TAB=$(grep -c "$LOCAL16" "$OUT/r16r.xml")
  PIDA16=$(proc_anchor)
  PIDOK16=0; case "$PIDB16" in *none*) : ;; *) [ "$PIDB16" != "$PIDA16" ] && PIDOK16=1 ;; esac
  # Anchored: `restore branch=hot-only` is a prefix of `restore branch=hot-only-remote`, which MainActivity logs
  # for the other restore path, so an unanchored count here also counts the remote branch's line.
  BR16H=$(tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -c 'restore branch=hot-only$')
  BR16R=$(tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -c 'restore branch=reopen')
  BR16E="restore branch lines after the restart: hot-only=$BR16H reopen=$BR16R; process before the kill [$PIDB16] after the restart [$PIDA16]"
  if [ "$R16TYPED" -lt 1 ]; then
    resn R-ENC-16LE-FILE-GONE "not reached: the typed marker never reached the buffer (nodes: $R16TYPED), so the doc was never dirty and hot exit would not have stored it" "r16pre.xml"
    R16R=0
  elif [ "$R16GONE" != "gone" ]; then
    resn R-ENC-16LE-FILE-GONE "not reached: $LOCAL16 is still on the device after the delete ($R16GONE), so the restore could reopen it and this run is not testing the unavailable-file branch" "r16-after-restart.png"
    R16R=0
  elif [ "$PIDOK16" != 1 ]; then
    resn R-ENC-16LE-FILE-GONE "not reached: the app process was not replaced by the restart, so nothing below was measured after it ($BR16E)" "r16-after-restart.png"
    R16R=0
  elif [ "$RS16" = 0 ]; then
    resn R-ENC-16LE-FILE-GONE "not reached: the app did not come back to an editor after the restart" "r16-after-restart.png"
    R16R=0
  elif [ "$BR16H" -lt 1 ]; then
    resn R-ENC-16LE-FILE-GONE "the restore never named the hot-only branch, so the branch this row certifies was not shown to have run ($BR16E)" "r16-after-restart.png; logcat-full.txt"
    R16R=0
  elif [ "$BR16R" -ge 1 ]; then
    res R-ENC-16LE-FILE-GONE "the restore took the reopen branch for a file that is gone, so this tab did not come from the hot store ($BR16E)" 0 "r16-after-restart.png; logcat-full.txt"
    R16R=0
  elif [ "$R16MARK" -lt 1 ]; then
    resn R-ENC-16LE-FILE-GONE "the tab came back without the typed marker (marker nodes: $R16MARK, '$LOCAL16' title nodes: $R16TAB), so its text did not come from the hot store" "r16-after-restart.png r16pre.xml"
    R16R=0
  else
    res R-ENC-16LE-FILE-GONE "with the file deleted, the tab is restored from hot exit with its text: the restore logged branch=hot-only after the restart AND the dump holds the typed marker - neither half alone is the claim" 1 "marker nodes after restart: $R16MARK; file after rm: $R16GONE; $BR16E"
    R16R=1
  fi
else
  resn R-ENC-16LE-FILE-GONE "precondition: the UTF-16LE tab never opened (see R-ENC-16LE-OPEN)" "r16pre.xml"
  R16R=0
fi

# ===== R-ENC-16LE-STATUS: what the status line SAYS about a restored UTF-16LE tab - a UI row =====
# This asserts the label and only the label. It is not evidence about the bytes: in run 47726499584 the label read
# "UTF-16LE BOM" while the writer was handed bom=false at the same moment, so a green here means the app is telling
# the user something, not that the file says it. R-ENC-16LE-BOM-AFTER-RESTORE is where the bytes are decided.
# It is kept because the label is what a person reads, and a label that drifts from the writer is its own defect.
if [ "$R16R" = 1 ]; then
  ENC16S=$(ENCSTATUS "$OUT/r16r.xml"); S16L=${ENC16S%%|*}; S16E=${ENC16S##*|}
  if [ "$S16L" = NONE ]; then
    resn R-ENC-16LE-STATUS "the restart dump carries no status line, so what the app says on screen was not read" "r16-after-restart.png"
  else
    case "$S16L" in
      "UTF-16LE BOM") S16OK=1 ;;
      *) S16OK=0 ;;
    esac
    [ "$S16E" = "CRLF" ] || S16OK=0
    res R-ENC-16LE-STATUS "the status line of the restored tab reads exactly 'UTF-16LE BOM  CRLF' - the label's claim, not a statement about the bytes (read '$S16L' with '$S16E'; the same run read '${ENC16O:-not read}' before the restart; the bytes are R-ENC-16LE-BOM-AFTER-RESTORE's verdict)" "$S16OK" "status line after the restart: $ENC16S; before the restart: ${ENC16O:-not read}; ${BR16E:-anchor not recorded}; r16-after-restart.png"
  fi
else
  resn R-ENC-16LE-STATUS "not reached: no restored UTF-16LE tab to read the label off (see R-ENC-16LE-FILE-GONE)" "r16-after-restart.png"
fi

# ===== R-ENC-16LE-BOM-AFTER-RESTORE: the bytes a restored tab writes carry the BOM =====
# This is the row that discriminates the BOM fix on a device. It used to require the hot-only branch on the theory that
# a restored picker-opened file always comes from the hot store; run 47729342211 measured the opposite - with the file
# still on disk the restore took `restore branch=reopen` (hot-only=0 reopen=1) - so the row now measures what the user
# actually gets on that path, and the swallowed SecurityException at MainActivity:4470-4477 is recorded as its own
# finding rather than being hidden behind a branch requirement. The fixture stays on
# disk, the edit is typed after the open, and the save is the only thing that can put the typed marker in a file:
# a save that never happened cannot satisfy this row, and a save that happened on an unfixed build writes 66 00
# where a fixed one writes ff fe.
BOM16=renc16bom.txt
python3 - "$BOM16" <<'PYF' > /tmp/renc16bom.bin
import sys
sys.stdout.buffer.write("first line\r\nBOM row marker line\r\n".encode("utf-16"))
PYF
adb push /tmp/renc16bom.bin "/sdcard/Download/$BOM16" >/dev/null 2>&1
adb exec-out cat "/sdcard/Download/$BOM16" > "$OUT/renc16bom-before.bin" 2>/dev/null
BOMFIX=$(measure "$OUT/renc16bom-before.bin" "BOM row marker line" utf16le); BOMFIXRC=$?
if [ "$BOMFIXRC" != 0 ]; then
  resn R-ENC-16LE-BOM-AFTER-RESTORE "not reached: the pushed fixture is not a UTF-16LE file with a BOM holding its marker ($BOMFIX)" "renc16bom-before.bin"
  BOMR=0
else
  fresh clear
  saf_open "$BOM16" 4
  dismiss_welcome r16b0 || { resn R-ENC-16LE-BOM-AFTER-RESTORE "not reached: the welcome overlay would not close after the clear, so nothing below was measured" "r16b0.xml"; BOMR=0; }
  dump_row R-ENC-16LE-BOM-AFTER-RESTORE
  shot r16b-open; texts r16b >/dev/null
  BOMTXT=$(grep -c 'BOM row marker line' "$OUT/r16b.xml")
  ENC16B=$(ENCSTATUS "$OUT/r16b.xml"); B16L=${ENC16B%%|*}
  if [ "$BOMTXT" -lt 1 ]; then
    resn R-ENC-16LE-BOM-AFTER-RESTORE "the picker did not open $BOM16 with its text in the dump (nodes: $BOMTXT)" "r16b-open.png"
    BOMR=0
  elif [ "$B16L" != "UTF-16LE BOM" ]; then
    resn R-ENC-16LE-BOM-AFTER-RESTORE "the opened tab's status line does not name UTF-16LE BOM (read '$ENC16B'), so this run is not testing a UTF-16LE tab" "r16b-open.png"
    BOMR=0
  else
    tap_editor re5 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; CE; txt "ZMbom16"; sleep 7
    texts r16bpre >/dev/null; BOMTYPED=$(grep -c 'ZMbom16' "$OUT/r16bpre.xml")
    if [ "$BOMTYPED" -lt 1 ]; then
      tap_editor re6 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; txt "ZMbom16"; sleep 7
      texts r16bpre >/dev/null; BOMTYPED=$(grep -c 'ZMbom16' "$OUT/r16bpre.xml")
    fi
    markl
    adb shell am force-stop $PKG; sleep 2
    adb shell am start -n $PKG/.MainActivity >/dev/null
    RSB=0; for i in $(seq 1 30); do sleep 1; texts r16br >/dev/null; grep -qE 'Ln [0-9]+, Col' "$OUT/r16br.xml" && { RSB=1; break; }; done
    sleep 2; shot r16b-after-restart
    BOMMARK=$(grep -c 'ZMbom16' "$OUT/r16br.xml")
    BBRH=$(tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -c 'restore branch=hot-only$')
    BBRR=$(tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -c 'restore branch=reopen')
    BBRE="restore branch lines after the restart: hot-only=$BBRH reopen=$BBRR"
    if [ "$BOMTYPED" -lt 1 ]; then
      resn R-ENC-16LE-BOM-AFTER-RESTORE "not reached: the typed marker never reached the buffer (nodes: $BOMTYPED), so the doc was never dirty and hot exit would not have stored it" "r16bpre.xml"
      BOMR=0
    elif [ "$RSB" = 0 ]; then
      resn R-ENC-16LE-BOM-AFTER-RESTORE "not reached: the app did not come back to an editor after the restart" "r16b-after-restart.png"
      BOMR=0
    elif [ "$BOMMARK" -lt 1 ]; then
      resn R-ENC-16LE-BOM-AFTER-RESTORE "the tab came back without the typed marker (nodes: $BOMMARK), so its text did not come from the hot store" "r16b-after-restart.png r16bpre.xml"
      BOMR=0
    elif [ $((BBRH + BBRR)) -lt 1 ]; then
      resn R-ENC-16LE-BOM-AFTER-RESTORE "the restore logged no branch at all, so this tab is not shown to have been restored ($BBRE)" "r16b-after-restart.png; logcat-full.txt"
      BOMR=0
    else
      # Save. Ctrl+S first, because that is the route a user takes; if it cannot write - no access after the restart -
      # the row says so and uses Save As, and the evidence names which route produced the bytes.
      tap_editor re7 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; ctrl s; sleep 6
      SAVED=$(adb shell "ls /sdcard/Download/$BOM16 2>/dev/null" | tr -d '\r' | head -1)
      # THREE STATES, NOT TWO. `[ -n "$SAVED" ] && adb exec-out cat ...` with the python's 0 made a pull that FAILED look
      # exactly like a Ctrl+S that wrote nothing - and the row then switched to Save As and reported on that route, which is
      # a verdict about a different command than the one it says it measured. A file that is not there is a reading and
      # takes the Save As route; a file that is there and cannot be read abstains, because which route Ctrl+S took is then
      # unknown and no route is honest.
      CSWHY=""
      if [ -n "$SAVED" ]; then
        if ! adb exec-out cat "$SAVED" > "$OUT/renc16bom-cs.bin" 2>/dev/null; then
          CSWHY="the file Ctrl+S wrote ($SAVED) could not be pulled back off the device, so which route to take was not established"
        elif ! CSMARK=$(python3 -c "import sys;d=open('$OUT/renc16bom-cs.bin','rb').read() if __import__('os').path.exists('$OUT/renc16bom-cs.bin') else b'';print(d.count('ZMbom16'.encode('utf-16-le')))" 2>/dev/null); then
          # THIS BRANCH CANNOT FIRE FOR A MISSING FILE, AND NOTHING MAY COUNT IT AS A GUARD: the python reads the bytes when
          # the path exists and prints 0 when it does not, so a missing file exits 0 and is caught by the pull above. What is
          # left is a python that fails outright - a route check, not a guard.
          CSWHY="the marker count in $OUT/renc16bom-cs.bin could not be taken, so which route Ctrl+S took is not known"
        fi
      else
        CSMARK=0
      fi
      ROUTE="Ctrl+S"
      if [ -n "$CSWHY" ]; then
        # NOTHING IS SAVED ON THIS LEG: out.bin stays empty and the row below reports NO-SIGNAL with this sentence as the
        # route, so the abstention costs no restructuring and cannot be mistaken for a save that failed.
        rm -f "$OUT/renc16bom-out.bin"   # a copy left by an earlier run must not be measured as this one's save
        ROUTE="unmeasured: $CSWHY"
      elif [ "$CSMARK" -lt 1 ]; then
        ROUTE="Save As (Ctrl+S did not write: the restored tab has no access to its old file)"
        tap_editor re8 || echo "  $EDITOR_TAP_WHY" >&2; sleep 1; cshift s; sleep 5; shot r16b-saveas
        tapt r16bsa0 'renc16bom|Save as|File name' && { adb shell input keycombination $CTRL 29; sleep 1; txt "renc16bomout.txt"; sleep 1; }
        tapt r16bsa1 '^SAVE$|^Save$' || tapt r16bsa2 '^SAVE$|^Save$'
        sleep 5; texts r16bpost >/dev/null; shot r16b-saved
        SAVED=$(adb shell "ls /sdcard/Download/renc16bomout.txt 2>/dev/null" | tr -d '\r' | head -1)
        [ -n "$SAVED" ] || SAVED=$(adb shell "find /sdcard -name renc16bomout.txt 2>/dev/null" | tr -d '\r' | head -1)
        [ -n "$SAVED" ] && adb exec-out cat "$SAVED" > "$OUT/renc16bom-out.bin" 2>/dev/null
      else
        cp "$OUT/renc16bom-cs.bin" "$OUT/renc16bom-out.bin" 2>/dev/null
      fi
      ENC16P2=$(ENCSTATUS "$OUT/r16bpost.xml" 2>/dev/null)
      if [ ! -s "$OUT/renc16bom-out.bin" ]; then
        # THE ABSTENTION CITES ONLY WHAT ITS OWN LEG WROTE. r16b-saved.png is taken on the Save As route alone (shot r16b-saved,
        # after the SAVE tap), so citing it from the unmeasured route named a file that route never wrote - the
        # cites-what-it-never-wrote defect standing inside the fix for a different one. The "ls of both paths empty" clause is
        # the same shape: that is what the Save As route asked (ls, then find), while on the unmeasured route the reason is
        # CSWHY and no ls was taken at all.
        if [ "${ROUTE#unmeasured}" != "$ROUTE" ]; then
          resn R-ENC-16LE-BOM-AFTER-RESTORE "no saved file to measure after the restart (route: $ROUTE)" "$BBRE"
        else
          resn R-ENC-16LE-BOM-AFTER-RESTORE "no saved file to measure after the restart (route: $ROUTE; ls of both paths empty)" "r16b-saved.png (the saved-file listing after Save As); $BBRE"
        fi
      else
        OUTB=$(measure "$OUT/renc16bom-out.bin" "ZMbom16" utf16le); OUTBRC=$?
        if [ "$OUTBRC" = 2 ]; then
          resn R-ENC-16LE-BOM-AFTER-RESTORE "the saved file could not be read back ($SAVED): $OUTB" "renc16bom-out.bin; $BBRE"
        else
          res R-ENC-16LE-BOM-AFTER-RESTORE "a tab that comes back after a restart writes UTF-16LE with its BOM: the saved bytes start ff fe and hold the typed marker (restored on the branch the log names, file still on disk)" $([ "$OUTBRC" = 0 ] && echo 1 || echo 0) "$OUTB; route: $ROUTE; $BBRE; status line after save (evidence only): $ENC16P2"
        fi
      fi
    fi
  fi
fi

kill $LCPID 2>/dev/null
cat "$OUT/results.md"
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"
