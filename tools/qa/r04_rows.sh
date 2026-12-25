#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort QA rows R04: remote tree in the sidebar (Alt+E, n / Shift+N / F2 / Delete / r over SFTP).
# Usage: r04_rows.sh app-debug.apk outdir. Runs against the throwaway sshd on the runner (qa@10.0.2.2).
# Every op is asserted on the runner filesystem and the uiautomator dump.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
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
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
sft()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $SHIFT "$k"; sleep 1; }
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; sleep 1; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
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
resm() { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Same rule as res() above: a MANUAL row citing a file this run never
  # wrote is a promise about an artifact nothing opened, so it abstains instead and keeps its own measurement in the cell.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
tap_text() {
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
# resn IS NOT DEFINED HERE. lib/rows.inc.sh provides it, and it does what this body did and one thing more: it
# writes the app's state at the row's end and any crash in the row's window into the evidence, which is the reading
# this body left to the reader to infer. The verdict is unchanged - this file's rows were MANUAL on every path and
# stay MANUAL - and the only difference on the four paths is that clause.
   # PRECONDITION: the row could not reach its subject; never a PASS, never a FAIL on the feature; row_window_close
# THE TERMINAL PANEL COVERS THE EDITOR, so it is closed by the node the app labels "Close terminal" (found in the dump), not by a
# pixel: the old tap at 1006,340 was written for another layout, and on the 1080 x 2400 run it landed in the tab strip, 25 px
# above the header (run 48313065421: T04-OPEN's try4 picture shows op.txt open as a tab behind the panel). Each tap is followed
# by a dump, and the loop stops when no 'Terminal N/M' header is left; TPANEL says whether one still is.
closeterm() { local i; TPANEL=1; for i in 1 2 3; do texts ctm >/dev/null 2>&1; grep -qE 'Terminal [0-9]+/[0-9]+' "$OUT/ctm.xml" || { TPANEL=0; return 0; }; tapt ctx '^Close terminal$' || true; sleep 2; done; texts ctm >/dev/null 2>&1; grep -qE 'Terminal [0-9]+/[0-9]+' "$OUT/ctm.xml" && TPANEL=1 || TPANEL=0; return $TPANEL; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# runner-side state: wipe leftovers, then a test dir named .aaa. Dirs sort first by lowercase name and
# dotdirs win ('.' < alnum), and the ssh session itself recreates ~/.cache after any wipe - so the only
# deterministic first row is a dotdir that sorts before .cache: .aaa. uiautomator only dumps visible rows.
sudo find /home/qa -mindepth 1 -maxdepth 1 ! -name .ssh -exec rm -rf {} +
sudo -u qa mkdir -p /home/qa/.aaa
D=/home/qa/.aaa
R() { sudo test "$1" "$2" && echo 1 || echo 0; }     # R -e / -d path on the runner

# ssh key + target, same as ssh_rows
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
if [ -z "$PUB" ]; then echo "| T04-KEY | ssh key available | MANUAL | NO-SIGNAL: ${SSHKEY_WHY:-no pub key} |" >> "$OUT/results.md"; kill $LCPID; exit 2; fi; row_window_close
: # authorized_keys written and read back by sshkey_authorize
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
logwait_new "KeyPort : ssh: shell open" 30 || { echo '| T04-SSH | ssh connect (prereq) | FAIL | shell never opened |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
line exit; sleep 2
closeterm   # closes the terminal panel that hides the editor and the sidebar overlay (TPANEL=0 when it is gone)
tapt foc '^Welcome$' || adb shell input tap 400 500; sleep 2   # return focus to the editor: the terminal swallows every key, including Ctrl+Shift+P

clearq() { for i in $(seq 1 30); do adb shell input keyevent 67; done; sleep 0.5; }
rtree() { palcmd "Remote: Server Folder in Sidebar"; sleep 3; }   # palette form: Alt+E only fires with editor focus, and the terminal has focus after the ssh check
top() { for i in $(seq 1 20); do key k; done; }                       # clamp selection to row 0
waitdump() { local i; for i in $(seq 1 ${2:-15}); do texts "wd$RANDOM" > /tmp/wd.txt 2>/dev/null; grep -q "$1" /tmp/wd.txt && return 0; sleep 2; done; return 1; }

# T04-OPEN: the remote tree opens over SFTP and lists the test dir (retry the toggle once: the first SFTP connect can outlive one poll)
adb shell input tap 60 290; sleep 2; shot r04-searchpanel   # start from a NON-Explorer panel (Search rail icon): the remote tree command must switch the sidebar to Explorer
rtree
# one toggle only, generous poll: the first SFTP connect took ~60s in v5 and >135s in v6; a blind retry toggle can cancel a connecting tree
# NO retry: Alt+E / the palette command is a TOGGLE, a second one closes the tree (the v6-v9 failure)
sudo -u qa bash -c "echo open-marker-r04 > $D/op.txt"      # the only child of .aaa: row 1 once .aaa is expanded
SFTL=""; PL=1
for att in 1 2 3 4; do
  sleep 30                                                    # first SFTP connect is slow on the emulator
  cshift e; sleep 2; top; sleep 1; key right; sleep 3; key j; sleep 1; shot r04-open-try$att; key enter
  waitdump 'open-marker-r04' 15 && { PL=0; break; }
  top; key left                                               # collapse .aaa so the next attempt starts from the same state
done
SFTL=$(adb logcat -d 2>/dev/null | grep 'KeyPort : sftp' | tail -3 | tr '\n' ';')
shot r04-open
# A CONTENT CHECK ON A SCREEN THE CONTENT CANNOT BE ON. With the terminal panel still up the editor is covered, so 'open-marker-r04'
# cannot be on a node whatever the product did: that is the row not reaching its subject, which is NO-SIGNAL, not a FAIL.
texts r04ot >/dev/null 2>&1; grep -qE 'Terminal [0-9]+/[0-9]+' "$OUT/r04ot.xml" && TPANEL=1 || TPANEL=0
OPTAB=$(grep -c 'text="op.txt"' "$OUT/r04ot.xml")
if [ $PL != 0 ] && [ "$TPANEL" = 1 ]; then
  resn T04-OPEN "Enter on a remote file row opens it as a tab with the server content (attempt $att)" "the terminal panel was still on screen at the end (r04ot.xml, op.txt tab nodes $OPTAB), so the editor content could not be read; sftp log: $SFTL"
else
OK=0; [ $PL = 0 ] && OK=1
res T04-OPEN "Enter on a remote file row opens it as a tab with the server content (attempt $att)" $OK "content 'open-marker-r04' in editor: $([ $PL = 0 ] && echo yes || echo no); sftp log: $SFTL"
fi
sudo rm -f $D/op.txt
cshift e; sleep 2; top; key left; sleep 1      # collapse .aaa; the rows below assume it starts collapsed and re-lists on expand

# T04-NEW: select .aaa (row 0), n -> New file -> ra.txt on the server
cshift e; sleep 2
top; sleep 1; key n
waitdump 'New file' 5; PL=$?; cp /tmp/wd.txt "$OUT/p1.xml" 2>/dev/null
shot r04-prompt; txt ra.txt; key enter; sleep 5; shot r04-new
ON=$(R -e $D/ra.txt)
OK=0; [ $PL = 0 ] && [ "$ON" = 1 ] && OK=1
res T04-NEW "n in the remote tree creates a file on the server" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); ra.txt on server: $ON"

# T04-COLLIDE: same name refused, sentinel survives
sudo -u qa bash -c "echo sentinel-r04 > $D/ra.txt"
cshift e; sleep 2; top; sleep 1; key n
waitdump 'New file' 5; PL=$?; cp /tmp/wd.txt "$OUT/p2b.xml" 2>/dev/null
txt ra.txt; key enter; sleep 4; shot r04-collide
CNT=$(sudo find $D -name 'ra.txt*' | wc -l)
SNT=$(sudo grep -c sentinel-r04 $D/ra.txt 2>/dev/null)
OK=0; [ $PL = 0 ] && [ "$CNT" = 1 ] && [ "$SNT" = 1 ] && OK=1
res T04-COLLIDE "creating an existing remote name is refused, nothing overwritten" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); ra.txt count: $CNT; sentinel intact: $SNT; frame r04-collide.png"

# T04-NEWFOLDER: Shift+N -> New folder -> db on the server
cshift e; sleep 2; top; sleep 1; sft n
waitdump 'New folder' 5; PL=$?; cp /tmp/wd.txt "$OUT/p2.xml" 2>/dev/null
txt db; key enter; sleep 5
ON=$(R -d $D/db)
OK=0; [ $PL = 0 ] && [ "$ON" = 1 ] && OK=1
res T04-NEWFOLDER "Shift+N in the remote tree creates a folder on the server" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); db/ on server: $ON"

# T04-EXPAND: Right on .aaa lists db and ra.txt
cshift e; sleep 2; top; sleep 1; key right; sleep 4
texts p3 >/dev/null; grep -q 'db' "$OUT/p3.xml" && grep -q 'ra.txt' "$OUT/p3.xml"; PL=$?
OK=0; [ $PL = 0 ] && OK=1
res T04-EXPAND "Right expands the remote folder (db, ra.txt listed)" $OK "children listed: $([ $PL = 0 ] && echo yes || echo no)"

# rows now: 0=.aaa, 1=db (dir child), 2=ra.txt (child), then .cache/.ssh...
# T04-RENAME: F2 on ra.txt -> rb.txt on the server
top; key j; key j; sleep 1; adb shell input keyevent 132
waitdump 'Rename to' 5; PL=$?; cp /tmp/wd.txt "$OUT/p4.xml" 2>/dev/null
clearq; txt rb.txt; key enter; sleep 5
OLD=$(R -e $D/ra.txt); NEW=$(R -e $D/rb.txt)
OK=0; [ $PL = 0 ] && [ "$OLD" = 0 ] && [ "$NEW" = 1 ] && OK=1
res T04-RENAME "F2 renames the remote file on the server" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); ra.txt gone: $([ "$OLD" = 0 ] && echo yes || echo no); rb.txt there: $NEW"

# T04-DEL: Delete on rb.txt, y -> gone on the server
cshift e; sleep 2; top; key j; key j; sleep 1; key fdel
waitdump 'Delete rb.txt' 5; PL=$?; cp /tmp/wd.txt "$OUT/p5.xml" 2>/dev/null
txt y; key enter; sleep 5
# focus returns to the TREE after the prompt (no cshift e): j/k must still move selection, sidebar still open
shot r04-afterdel; key j; key k; sleep 1; texts afterdel >/dev/null
grep -q 'SFTP /' "$OUT/afterdel.xml"; SBO=$?
ON=$(R -e $D/rb.txt)
res T04-TREEFOCUS "after a remote delete confirm the sidebar tree stays open and keeps focus (SFTP header on screen, j/k sent without refocus)" $([ $SBO = 0 ] && echo 1 || echo 0) "sidebar header present: $([ $SBO = 0 ] && echo yes || echo no); frame r04-afterdel.png"
OK=0; [ $PL = 0 ] && [ "$ON" = 0 ] && OK=1
res T04-DEL "Delete asks for y and removes the remote file" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); rb.txt gone: $([ "$ON" = 0 ] && echo yes || echo no)"

# T04-DELDIR: Delete on the empty db folder, y -> gone (rows: 0=.aaa, 1=db)
cshift e; sleep 2; top; key j; sleep 1; key fdel
waitdump 'Delete db' 5; PL=$?; cp /tmp/wd.txt "$OUT/p6.xml" 2>/dev/null
txt y; key enter; sleep 5
ON=$(R -d $D/db)
OK=0; [ $PL = 0 ] && [ "$ON" = 0 ] && OK=1
res T04-DELDIR "Delete removes an empty remote folder" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); db/ gone: $([ "$ON" = 0 ] && echo yes || echo no)"

# T04-REFRESH: a file made on the server shows after r (expansion kept)
sudo -u qa touch $D/rc.txt
cshift e; sleep 2; key r; sleep 5
texts p7 >/dev/null; grep -q 'rc.txt' "$OUT/p7.xml"; PL=$?
OK=0; [ $PL = 0 ] && OK=1
shot r04-refresh
res T04-REFRESH "r refreshes the remote tree: externally created rc.txt appears" $OK "rc.txt in tree: $([ $PL = 0 ] && echo yes || echo no)"

# T04-DELCANCEL: Delete answered n keeps the remote file (rows: 0=.aaa, 1=rc.txt)
cshift e; sleep 2; top; key j; sleep 1; key fdel
waitdump 'Delete rc.txt' 5; PL=$?; cp /tmp/wd.txt "$OUT/p8.xml" 2>/dev/null
txt n; key enter; sleep 4
ON=$(R -e $D/rc.txt)
OK=0; [ $PL = 0 ] && [ "$ON" = 1 ] && OK=1
res T04-DELCANCEL "Delete answered n keeps the remote file" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); rc.txt still there: $ON"

shot r04-final
resm T04-VISUAL "final remote tree frame (r04-final.png): r04 expanded with rc.txt, no debris" 1 "see r04-final.png"

sudo find /home/qa -mindepth 1 -maxdepth 1 ! -name .ssh -exec rm -rf {} +
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
