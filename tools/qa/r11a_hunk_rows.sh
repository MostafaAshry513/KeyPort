#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort R11a rows: stage ONE hunk of a two-hunk file from the git panel and from the git palette, on the emulator.
# Usage: r11a_hunk_rows.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner (qa@10.0.2.2, never the user's VPS) and owns its fixture at /home/qa/r11a.
#
# EXPECT=fix (default): the rows assert the route works - the hunk under the view is in the commit and the other
# hunk is still in the working tree.
# EXPECT=stub: the SAME steps against the control build, whose stageHunks stages the whole file. The rows must go
# red there, so the control rows PASS only when the route failed. That is the control that makes these rows mean
# something: a row that cannot fail on whole-file staging is a green that cannot go red.
#
# The assertions read the server repo (git show HEAD:two.txt, git diff --cached and the file on disk), never the
# pane's footer text: a footer saying "staged" is not evidence that anything was staged.
#
# conditional row: R11A-CTL-PANEL - written only on the control build (EXPECT=stub), where control_assert.py requires it
# against mutations/stage-whole-file.patch; never due on the fix run, whose own rows are the measurement it guards.
# conditional row: R11A-CTL-PALETTE - written only on the control build (EXPECT=stub), where control_assert.py requires it
# against mutations/stage-whole-file.patch; never due on the fix run, whose own rows are the measurement it guards.
#
# ROWS NAVIGATE BY THE LABEL THE APP NAMES, NEVER BY COUNTING PRESSES. panelKey logs the row each key acted on
# (MainActivity.kt:304-308, "panel key ... sel=<from>-><to> of <n> '<label>' -> <did>") and panel_goto reads that label
# back one step at a time. A row that counts presses asserts a list shape it does not own, and the two lists here are not
# the same shape: run 50773545175 pressed k,k,k,j and the ten-row git panel logged "sel=1->1 of 10 'Refresh' -> act",
# so Enter landed on Refresh and no commit prompt opened, while the eighteen-row palette took the same keys to
# 'Commit staged...' and passed on the same build. A row that needs to reach a particular row asks the app where it is.
#
# RECORD, and it invalidates rows that were already quoted as evidence: run 47631277682 (886b018) dispatched the
# feature job and the control job together, and qa-multi.yml takes ONE build_run_id, so the control job downloaded the
# FEATURE apk - both jobs report app-debug.apk 44,007,987 bytes, the same file. Every R11A-CTL-* row in that run was
# therefore attesting "the feature is red" against the feature build, which is a red that satisfies a control for the
# wrong reason. Those CTL rows are not evidence. The control half needs its own dispatch, against the stub build's own
# run id. What the run did establish: PANEL-ENTRY green on a warning-free fixture with a real "  M  two.txt",
# PALETTE-ROUTE green with the full pane in pane2.xml, and the pane header going 2 added/2 removed -> 1 added/1 removed
# after Enter, i.e. the palette route staging one hunk on the feature build.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-r11a-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
. "$(dirname "$0")/lib/palette_rows.inc.sh"   # palette_verdict(): a palette with no rows abstains, a palette with rows decides
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
. "$(dirname "$0")/lib/screen.inc.sh"   # texts(): the dump as text, the reader this file called without sourcing it
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
# Ctrl+Enter is the second action of a git panel or git palette row: it opens the file's hunks.
# THE CHORD'S KEY IS NAMED, NOT TYPED. A bare 66 here was the one keycode in this script written as a number: every
# other chord reads ${K[...]}, and keycode_check counts a bare number against a baseline entry keyed path:line:code - so
# moving this line by seven made the same Ctrl+Enter look like a new finding and its old entry look deleted, and dev B had
# to hand-move the baseline. Naming the key retires the entry instead of maintaining it.
centry(){ local k; k=$(keycode_checked enter) || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
line()  { txt "$1"; key enter; sleep 1; }
KBOK=0
kbup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
hidekb(){ [ "$KBOK" = 1 ] || return 0; local k i; k=$(keycode_checked back) || exit 2; for i in 1 2 3; do kbup || return 0; adb shell input keyevent "$k"; sleep 1; done; }
shot()  { hidekb; adb exec-out screencap -p > "$OUT/$1.png"; }
# THIS SCRIPT USED TO CARRY ITS OWN dump() AND IT IS GONE ON PURPOSE. The local body was one line with no exit status, no
# retry and no freshness proof, and because it was defined after lib/dump.inc.sh was sourced (through lib/openfile.inc.sh)
# it SHADOWED the library's: every dump in this file - twenty rows - landed on the body that cannot fail, so a dump that
# never happened left the previous screen in $OUT/<name>.xml and the row judged it. That is the defect the library exists
# to remove, and it was live in this file the whole time. The library's dump is now the one that runs: it removes the
# device file first, retries, asks for --compressed on empty output, writes dump-stats.txt and keeps the first failure
# reason in $OUT/dumpfail-<name>.txt.
#
# AND lib/screen.inc.sh WAS NOT IN THIS FILE'S CLOSURE EITHER. `texts` is that library's reader, and this script called
# `texts sftp-wait` without sourcing it - thirty "command not found" in a subshell whose stderr was discarded, which is
# why the 2026-12-27 run had no dump, no stats line and no reason: nothing ran at all. It is sourced below with the rest.
has()   { grep -q "$1" "$OUT/$2.xml"; }
# A GUARD THE OPPOSITE LABEL CANNOT SATISFY. `has 'stage a hunk'` is true on the staged pane as well, because
# "unstage a hunk" CONTAINS "stage a hunk" - so a route that greps for the staging title passes on the pane whose
# staging is already done, and the row that exists to tell those two states apart certifies the one it is meant to
# catch. Found on the discard route by dev E: the row read green while measuring the opposite pane.
#
# The forbidden phrase is one the harness OWNS, not one it reads from the app: a guard must be able to say what must be
# absent without depending on the app's label set, or it is back to a substring that some future label can satisfy.
#
# THIS IS THE ONE FUNCTION THAT ASKS THE QUESTION. dev E's cut of the same guard also required the footer hint
# "Enter stages this hunk"; that is folded in here rather than kept beside it, because the hint is a footer that can be
# scrolled or absent while the opposite TITLE is the thing that actually fooled the route, and has_only already refuses
# a dump carrying the opposite title. One question, one answer, one place.
has_only() { # required forbidden dumpname : 0 only when the dump carries the first and not the second
  has "$1" "$3" || return 1
  ! has "$2" "$3"
}
pane_armed() { # dumpname : 0 when the staging pane is on screen and the staged pane is not
  has_only 'stage a hunk' 'unstage a hunk' "$1"
}

# THE PANEL LOGS WHICH ROW A KEY ACTED ON, AND IT IS THE ONLY THING IN THE APP THAT CAN SAY SO - no dump carries
# selected="true", so a row that reads only the prompt cannot tell "the key never arrived", "it acted on another row"
# and "it acted on this row and nothing opened" apart. The line is
#   panel key code=66 ctrl=false sel=1 of 3 'Commit staged...' -> act
# and a MISSING line is NO-SIGNAL, not a red: the row cannot accuse the product of a key it cannot see, and an app that
# does not emit the line has not been measured by this row at all.
panel_key_line() { # logcat start line -> the last panel-key line for Enter after that line, or empty
  panel_key_tail "${1:-1}" | grep -E 'code=(66|160) ' | tail -1
}

# panel_goto, panel_key_tail and panel_key_label live in lib/panel.inc.sh: three row scripts navigate panels and one copy
# is the point. panel_key_line below is this script's own question - the last Enter's line - and is built on that tail.
# THE PANE IS NOT A LOCAL RENDER, SO A FIXED WAIT MEASURES THE WAIT AND NOT THE PRODUCT. openHunkDiff
# (MainActivity.kt:4907-4992) runs on a Thread and makes four remote round trips before it can draw anything -
# repoRootOf's toplevel exec, git.indexText, cat-file -e HEAD:<rel>, then unstagedHunks - and only then does
# runOnUiThread { diffView = state }. On the first git interaction of a run those are cold, and the entry arm is the only
# arm that runs cold: it read FAIL at a fixed 4s while DISCARD-ROUTE and PALETTE-ROUTE, warm and later in the same run,
# passed on the same wait. So every route waits for the pane's own title, bounded, and records how long it took.
# THE INTERVAL IS NOT TUNED TO MAKE A ROW PASS. If the pane needs 6s the evidence says 6s; a pane that never comes says
# that too, with the seconds it waited.
wait_pane() { # dumpname : 0 when the pane title is in the dump, 1 after 20s; sets PANEWAIT to the seconds spent
  PANEWAIT=0
  while [ "$PANEWAIT" -lt 20 ]; do
    sleep 2; PANEWAIT=$((PANEWAIT + 2)); dump "$1"
    pane_armed "$1" && return 0
  done
  return 1
}

# AND THE KEYS ARE NOT SENT INTO A LIST THAT HAS NOT RENDERED: lib/panel.inc.sh carries wait_panel_row, the one copy, and
# the predicate here is entry_ok because only this script knows what its fixture's row looks like in a dump. The panel's
# first open of a run renders before its status read returns, so the chord sent then invoked Refresh's null action and
# the pane never opened - measured on 34e1c144, ten dumps over twenty seconds.
# A row that can go red on the parser bug this run exists to expose: the list must show a porcelain entry
# ("  M  two.txt" in the panel, " M two.txt" in the palette), not the text of git's own stderr. When git's warning
# lines are folded into the stream the app parses, the entry's status code becomes "wa" and its path becomes the rest
# of the warning, so the row is neither - and "two.txt appears somewhere in the dump" is then true for a dump that
# shows nothing but git's noise.
entry_ok() { # dumpname
  has 'warning:' "$1" && return 1
  has 'unable to access' "$1" && return 1
  grep -qE 'text="[ +]*M +two\.txt"' "$OUT/$1.xml"
}
# THE DISCARD ROUTE NEEDS THE ROW IN ITS UNSTAGED FORM, not merely a row. `entry_ok` says the panel holds a real
# porcelain entry; the hint says which side of the index it is on, and openHunkDiff(c.path, c.isStaged) opens a
# different view for each. A row offering "Enter stages the file" is the only one whose Ctrl+Enter can open the
# working-tree view with hunks in it.
row_unstaged() { entry_ok "$1" && has 'Enter stages the file' "$1"; }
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
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# A row whose evidence lives on the server cannot be failed for something it never touched: FIXTURE runs before the
# app is even started, and gating it on pidof reported "app not running" for a row whose own condition had passed.
res_srv() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# A row that could not reach its subject says so instead of writing PASS or FAIL about a screen it never read.
resn() { # id feature ok evidence
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | MANUAL | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 MANUAL NO-SIGNAL"; row_window_close; }
tap_text() {
  dump "$1" >/dev/null || return 1   # the certified read: a dump that fails empties $OUT/$1.xml and says why, instead of leaving the previous screen there to be tapped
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
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# --- the fixture: one file, two changes far enough apart to be two hunks (line 3 and line 25 of a 30-line file).
# --- The script owns it so it can run from any QA workflow, and rebuilds it between the two routes.
make_fixture() {
  sudo -u qa bash -c '
    set -e
    rm -rf /home/qa/r11a && mkdir -p /home/qa/r11a && cd /home/qa/r11a
    git init -q . && git config user.email qa@example.com && git config user.name qa && git config commit.gpgsign false
    # The app runs git inside the sshd session, where HOME is the runner own unreadable /home/runner, so git prints
    # "warning: unable to access .../.config/git/ignore" on stderr before the status it was asked for. A repo-local
    # excludesFile stops git reading the default one, so this fixture is warning-free: the rows then measure the
    # feature rather than git noise, and the parser bug they exist to catch has its own row (PANEL-ENTRY) instead of
    # being the reason every other row fails.
    : > /home/qa/.gitignore && git config core.excludesFile /home/qa/.gitignore
    # The same trap one door over: git add and git apply also read the default attributes file and print the same
    # "warning: unable to access .../.config/git/attributes" on stderr. Run 47631277682 showed it in the pane footer
    # where the outcome of the stage belongs. The fixture silences it so the rows measure the feature; the app defect
    # it exposed - the footer renders git stderr, so a warning replaces "staged" - is not fixed by this.
    : > /home/qa/.gitattributes && git config core.attributesFile /home/qa/.gitattributes
    seq 1 30 | sed "s/.*/line &/" > two.txt
    git add two.txt && git commit -qm base
    sed -i "3s/.*/line 3 FIRST/" two.txt
    sed -i "25s/.*/line 25 SECOND/" two.txt
  '
}
make_fixture
HUNKS=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
if [ "$HUNKS" = 2 ]; then
  res_srv FIXTURE "the fixture holds exactly two unstaged hunks in one file (line 3 and line 25)" 1 "git diff -U0 shows $HUNKS hunks"
else
  res_srv FIXTURE "the fixture holds exactly two unstaged hunks in one file (line 3 and line 25)" 0 "git diff -U0 shows $HUNKS hunks, expected 2"
  kill $LCPID 2>/dev/null; exit 1
fi
commit_has() { sudo -u qa git -C /home/qa/r11a show HEAD:two.txt 2>/dev/null | grep -c -- "$1"; }
work_has()   { sudo -u qa cat /home/qa/r11a/two.txt 2>/dev/null | grep -c -- "$1"; }
commits()    { sudo -u qa git -C /home/qa/r11a rev-list --count HEAD 2>/dev/null; }
# What the index holds right now. Without this the rows cannot tell "the hunk was staged and the commit never ran"
# from "nothing happened at all", because both leave HEAD and the working tree identical - which is how run
# 47631277682 read: the palette route HAD staged a hunk (its own pane header said 1 added, 1 removed) and the row
# still reported only "commits 1".
cached_has() { sudo -u qa git -C /home/qa/r11a diff --cached --no-color 2>/dev/null | grep -c -- "$1"; }

# Landscape, the same phone the screenshot tests use, and no soft keyboard over the frames.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2

# --- the app's ssh key, authorized on the throwaway sshd, then the shell the remote git commands ride on
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
res R11A-KEY "the app generated an ssh key for the test server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
KBOK=1
: # authorized_keys written and read back by sshkey_authorize
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
SSHOK=0; logwait_new "KeyPort : ssh: shell open" 30 || SSHOK=1
res R11A-SSH "ssh to the test server opens a shell (prerequisite: every git command here runs over it)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
line exit; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2
tapt foc '^Welcome$' || adb shell input tap 400 500; sleep 2

# THE FIXTURE HAS TO BE OPENED THE WAY THE PRODUCT OPENS A FOLDER. The Git panel reads remoteFs.cwd and nothing else
# (MainActivity.kt:2674-2678), so a local folder never fills it: run 52011133547 read 5 PASS, 2 FAIL and 12 MANUAL on a build
# whose panel was simply empty. RemoteFs.ensure() takes its target from the last `ssh user@host` typed in the terminal
# (RemoteFs.kt:28) and its key from the app's own vault, so the ssh above IS the connection - this is the browse.
#
# THE CONNECTION IS WAITED FOR, NOT SLEPT THROUGH. The palette's header carries the target and the directory it shows, and
# that directory stays empty until RemoteFs.ensure() has returned: on this box the chord at 01:23:05.259 reached the server
# at 01:23:10 (sshd: Accepted publickey for qa), so the old fixed `sleep 5; dump` photographed the palette while it was
# still opening and the row read the empty screen as "the browser never listed the folder". The wait is on the header
# carrying $RBASE, it has a budget, and a budget that runs out is a FAILURE this row names: the connection is the
# product's to finish (s.connect(15000), ch.connect(10000) in RemoteFs.kt:36-38, and a failure raises and toasts), so
# "it did not finish in N seconds" is a reading about the product, not an abstention.
#
# AND THE CORD IS NOT IN THE KEYMAP. Ctrl+Shift+R is the raw handler at MainActivity.kt:3207, which the keymap layer never
# sees, so a `keymap ... result=none` line here would say nothing about it: this row asserts the palette opened by its own
# header and never reads the keymap line at all.
#
# THE TARGET ROW IS BELOW THE FOLD. The palette opens on /home/qa with ../ .cache/ .config/ .npm/ .ssh/ dbgm/ go/ above it,
# and r11a/ took six DPAD_DOWNs to reach. The scroll is bounded, it dumps on every step, and the press is a tap on the row
# BY ITS TEXT from the dump that step just took - so a press that lands on .profile, which is what seven DOWN plus Enter
# did in the 03:0x reading, cannot happen here: a scroll that never reaches the row abstains naming the count, and a press
# is only ever made on a node the dump shows.
#
# WHAT THE ROW DECIDES. Whether tapping a folder row fills remoteFs.cwd, and the palette's own header is the witness: it
# reads $RBASE before the press and $RFIX after it. Reaching the row is the precondition, not the finding.
RFIX=/home/qa/r11a
RBASE=$(dirname "$RFIX")
RLEAF=$(basename "$RFIX")
REMOTE_OK=0
# REMOTE_WHY IS READ FURTHER DOWN, BY THE TWO palette_verdict CALLS THE GIT-PANEL ROWS MAKE. It was assigned by the old
# one-line fixture-open and this rewrite replaced that line, which left the variable read and never assigned - the
# unassigned-reads check caught it, not a reader. So every branch below assigns it to the sentence it emits: one text, used
# both as the row's own evidence and as the reason the panel rows abstain with, and never a leftover sentence describing a
# state this run did not reach.
REMOTE_WHY=""
REMOTE_FEAT="the fixture is open as a server folder and the browser's own header moved onto it, which is the only way the Git panel gets a directory to read: the palette header names $RFIX after the $RLEAF/ row was selected and opened with Enter, not $RBASE"
hdr_of() { # SCREEN TEXT -> the palette's own header line, or nothing when the screen carries none
  printf '%s\n' "$1" | grep -m1 -E "@[^ ]+ +/|^sftp" || true
}
# THE ROW PROVES ITS OWN INSTRUMENT BEFORE IT MEASURES. On 2026-12-27 this block ran thirty iterations of
# `texts sftp-wait` where `texts` was not in this script's closure at all: every call was "command not found" inside a
# subshell whose stderr was discarded, so the row reported "none of the 30 dumps of the palette could be read" without
# taking one dump. A row that cannot tell "my instrument is missing" from "the product said nothing" is not a row, so the
# three names it depends on are proved to exist first and their absence is its own named abstention.
RMISSING=""
for t in texts dump dump_why; do command -v "$t" >/dev/null 2>&1 || RMISSING="$RMISSING $t"; done
if [ -n "$RMISSING" ]; then
  REMOTE_WHY="this row cannot measure: its own helpers are missing from this script's closure (${RMISSING# }), so any dump it took would be unreadable and a verdict here would describe the instrument rather than the product"
  resn R11A-REMOTE "$REMOTE_FEAT" 0 "$REMOTE_WHY"
else
  cshift r
  RHDR0=""; RCONN=0; RREAD=0; RBUD=${R11A_CONNECT_BUDGET:-30}
  for i in $(seq 1 "$RBUD"); do
    # THE READ'S OWN STATUS IS CONSUMED, NOT SWALLOWED: texts returns non-zero when the dump could not be certified, and that
    # is the difference between "the screen says no directory yet" and "there was no screen". A read that tolerated failing
    # and was then counted would put an unread palette on the product's side of the verdict.
    RTXT=$(texts sftp-wait 2>/dev/null); TRC=$?
    if [ "$TRC" = 0 ] && [ -n "$RTXT" ]; then RREAD=$((RREAD + 1)); fi
    RHDR0=$(hdr_of "$RTXT")
    printf '%s\n' "$RTXT" | grep -q -- "$RBASE" && { RCONN=1; break; }
    sleep 1
  done
  shot r11a-sftp
  if [ "$RCONN" = 0 ] && [ "$RREAD" = 0 ]; then
    # A SCREEN NOBODY READ IS NOT A CONNECTION THAT DID NOT FINISH. The wait above judges a screen, so the case where no
    # screen was ever certified has to be separated from it: an unread palette and a palette that never got a directory are
    # two different findings, and the first one is about this instrument.
    RWHY=$(dump_why sftp-wait)
    REMOTE_WHY="none of the $RBUD dumps of the palette could be read, so whether the connection finished was never measured and remoteFs.cwd was never set: ${RWHY:-the dump helper recorded no reason, which is itself a defect in the instrument}"
    resn R11A-REMOTE "$REMOTE_FEAT" 0 "$REMOTE_WHY - sftp-wait.xml"
  elif [ "$RCONN" = 0 ]; then
    REMOTE_WHY="the connection to the server did not finish in ${RBUD}s: the palette's own header was read $RREAD time(s) and never carried $RBASE (last '${RHDR0:-no header line}'), so RemoteFs.ensure() had not returned, there was no directory for the browser to list and remoteFs.cwd was never set"
    res R11A-REMOTE "$REMOTE_FEAT" 0 "$REMOTE_WHY - sftp-wait.xml, frame r11a-sftp.png"
  else
    RSCROLL=0; RSEEN=""; RFOUND=0; SREAD=0
    for k in $(seq 1 "${R11A_SCROLLS:-12}"); do
      RTXT=$(texts sftp-scroll 2>/dev/null); TRC=$?
      RSCROLL=$k
      if [ "$TRC" = 0 ] && [ -n "$RTXT" ]; then SREAD=$((SREAD + 1)); fi
      RSEEN=$(printf '%s\n' "$RTXT" | grep -E '^(\.\./|[^ ][^ ]*/)$' | tr '\n' ' ')
      printf '%s\n' "$RTXT" | grep -qx -- "$RLEAF/" && { RFOUND=1; break; }
      key down
    done
    if [ "$RFOUND" = 0 ] && [ "$SREAD" = 0 ]; then
      SWHY=$(dump_why sftp-scroll)
      REMOTE_WHY="the palette opened at $RBASE but none of the $RSCROLL dumps taken while scrolling could be read, so whether $RLEAF/ was on screen was never measured and remoteFs.cwd stayed at $RBASE: ${SWHY:-the dump helper recorded no reason, which is itself a defect in the instrument}"
      resn R11A-REMOTE "$REMOTE_FEAT" 0 "$REMOTE_WHY - sftp-scroll.xml"
    elif [ "$RFOUND" = 0 ]; then
      REMOTE_WHY="the palette opened at $RBASE (header '${RHDR0:-unreadable}') but $RLEAF/ was not among its rows after $RSCROLL DPAD_DOWN scroll(s) (the rows it showed were ${RSEEN:-none}), so the fixture was never reachable from here, no press was made and remoteFs.cwd stayed at $RBASE"
      resn R11A-REMOTE "$REMOTE_FEAT" 0 "$REMOTE_WHY - sftp-scroll.xml, frame r11a-sftp.png"
    else
      # THE ROW IS OPENED WITH ENTER, NOT BY TAPPING ITS OWN TEXT. Measured on 2026-12-27 on build c0004ed9, same palette and
      # same seven DPAD_DOWN presses: with Enter the header went from "/home/qa" to "qa@10.0.2.2:22  /home/qa/r11a" at t0,
      # t3 and t8 - the update is immediate and no waiting is needed. The row used to tap the row's own text, the header
      # never moved, and that was reported as a product defect for three rounds while the product was doing the right thing
      # on the keystroke a person actually uses. The palette's selection follows DPAD_DOWN, so the press that opens the row
      # is the one made after scrolling to it, and tapping the text is not that press.
      key enter; sleep 2
      RHDR1=""; RCD=0; RCDBUD=${R11A_CD_BUDGET:-15}
      for j in $(seq 1 "$RCDBUD"); do
        RTXT=$(texts sftp-after 2>/dev/null || true)
        RHDR1=$(hdr_of "$RTXT")
        printf '%s\n' "$RTXT" | grep -q -- "$RFIX" && { RCD=1; break; }
        sleep 1
      done
      shot r11a-sftp-fixture
      if [ "$RCD" = 1 ]; then REMOTE_OK=1; else REMOTE_WHY="the $RLEAF/ row was selected after $RSCROLL DPAD_DOWN scroll(s) and opened with Enter, and the palette's header still read '${RHDR1:-unreadable}' ${RCDBUD}s later, so the press did not set remoteFs.cwd to $RFIX"; fi
      res R11A-REMOTE "$REMOTE_FEAT" "$REMOTE_OK" "the palette opened at $RBASE (header '${RHDR0:-unreadable}'), $RLEAF/ was reached after $RSCROLL DPAD_DOWN scroll(s) and opened with Enter, and the header after the press read '${RHDR1:-unreadable}': $RFIX in it: $([ "$RCD" = 1 ] && echo yes || echo no) - sftp-scroll.xml, sftp-after.xml, frames r11a-sftp.png r11a-sftp-fixture.png"
    fi
  fi
fi
key esc; sleep 1

# --- open the fixture repo's file so the remote working folder is the repo the git panel reads
CDONE=0
# THE DEVICE FOLDER THE PICKER ASKS FOR. openfile() defaults to kpproj under Documents, and every other row script
# creates it before it opens anything (accept_rows, arabic_ime_rows, breadcrumb_rows, clobber_rows, bracket_rows do the
# same mkdir). This one did not, so the picker entered Documents, found it empty, and the open was reported as a product
# refusal - the run's oopen1b dump carried "No items" and no kpproj row. The fixture the git panel reads is the remote
# repo this script builds over ssh; this is the local file the editor holds, and it carries the same two changes so the
# two readings agree.
adb shell mkdir -p /sdcard/Documents/kpproj >/dev/null 2>&1
printf 'line 1\nline 2\nline 3 FIRST\n' > /tmp/r11a_local_two.txt
seq 4 24 | sed 's/.*/line &/' >> /tmp/r11a_local_two.txt
printf 'line 25 SECOND\n' >> /tmp/r11a_local_two.txt
seq 26 30 | sed 's/.*/line &/' >> /tmp/r11a_local_two.txt
adb push /tmp/r11a_local_two.txt /sdcard/Documents/kpproj/two.txt >/dev/null 2>&1
openfile two.txt

# ===== route 1: the git panel, Ctrl+Enter on the changed file, Enter stages the hunk under the view =====
panel_git() { palcmd "View: Git Panel"; sleep 3; }
# THE KEYS FOLLOW THE PANEL'S OWN ROW, NOT THE OPEN. Four arms have failed this row, and 34e1c144 ruled out the last
# explanation that was not the product's: with the chord sent straight after the open, the pane title never appeared in
# ten dumps over twenty seconds, while PALETTE-ROUTE and DISCARD-ROUTE opened in two seconds in the same arm on the same
# build. The reason is in MainActivity.kt: panelKey clamps panelSel to the rows the panel has (:277-283), GitPanel
# composes "Refresh" unconditionally (:2009) and composes "Commit staged..." and the file rows only once the status read
# returns (:2013-2038), and Refresh's onAlt is null - so a chord sent before the list lands invokes nothing at all, and
# no pane can open however long the row waits afterwards. The first open of the panel is the only one that renders
# before its read returns, which is why only this arm failed.
# So the row waits for the panel's own row for the fixture file, bounded, and records how long the panel took to show it.
# If it never appears the row says NO-SIGNAL and names the wait: nothing was sent, so there is nothing to judge.
# PANEL-ENTRY's evidence is the dump the wait produced; when the chord opens the pane, Esc closes it and the panel is
# dumped again, because the row's own text is what that row reads.
# WHAT A DUMP CANNOT SETTLE, MEASURED RATHER THAN ASSUMED: in pan0.xml, pane1.xml and pane3.xml from run 50730698302 the
# only node carrying focused="true" is the CodeEditor, in all three - including the dump where the pane is open and the
# panel is covered - and no node in any of them carries selected="true". A dump can say whether the pane opened and
# nothing else, so no verdict here may rest on where the panel's selection was.
panel_git
if wait_panel_row pan0 entry_ok; then
  if panel_goto 'two.txt'; then
  centry
  wait_pane pane1 || true; shot r11a-pane-panel
  PRE1=$(entry_ok pan0 && echo 1 || echo 0)
  res PANEL-ENTRY "the git panel's row is a real unstaged porcelain entry for two.txt, not the text of git's stderr" "$PRE1" "frame r11a-panel.png; row offers to stage it: $(has 'Enter stages the file' pan0 && echo yes || echo no); git stderr in the dump: $(has 'unable to access' pan0 && echo yes || echo no); the panel showed its own row for the file after ${ROWWAIT}s of loading"
  if pane_armed pane1; then
    res PANEL-ROUTE "Ctrl+Enter on the panel row opens the diff route for that file with hunk staging armed" 1 "frame r11a-pane-panel.png; pane title in dump: yes, after ${PANEWAIT}s of waiting (pane1.xml); the panel's row for the fixture file was on screen before the keys, ${ROWWAIT}s after it opened (pan0.xml, frame r11a-panel.png)"
  elif [ "$PRE1" = 0 ]; then
    resn PANEL-ROUTE "Ctrl+Enter on the panel row for two.txt opens the diff route for that file with hunk staging armed" 0 "pan0.xml, the dump taken after the chord, carries no panel row for the fixture file (frame r11a-panel.png), so this arm cannot say whether the chord reached the panel at all; the pane title never appeared in ${PANEWAIT}s"
  else
    res PANEL-ROUTE "Ctrl+Enter on the panel row for two.txt opened no staging pane: pane1.xml carries no 'stage a hunk' with the 'Enter stages this hunk' hint after the chord (frame r11a-pane-panel.png), on the identical keys and waits that opened the discard pane in DISCARD-ROUTE in the same arm (frame r11a-pane-discard.png)" 0 "pane1.xml, dumped every 2s for ${PANEWAIT}s after the chord, never carried a hunk-staging title; the panel's own row for that file was on screen before the keys were sent, ${ROWWAIT}s after it opened (pan0.xml, frame r11a-panel.png), so the panel was loaded and up when the chord arrived. Where its selection was, a dump cannot say: no node carries selected=true and the only focused node is the CodeEditor"
  fi
  else
    resn PANEL-ENTRY "the git panel's row is a real unstaged porcelain entry for two.txt, not the text of git's stderr" 0 "the panel rendered its row but the app never named it as the selection: $PANEL_GOTO_WHY (pan0.xml is the dump the panel wait took, before any key)"
    resn PANEL-ROUTE "Ctrl+Enter on the panel row opens the diff route for that file with hunk staging armed" 0 "the chord was never sent: $PANEL_GOTO_WHY, so nothing reached the panel's row and no pane could open"
  fi
else
  resn PANEL-ENTRY "the git panel's row is a real unstaged porcelain entry for two.txt, not the text of git's stderr" 0 "the git panel never rendered its own row for that file: dumped every 2s for ${ROWWAIT}s after it opened (pan0.xml), so the row had nothing to read and nothing was sent into the panel"
  resn PANEL-ROUTE "Ctrl+Enter on the panel row opens the diff route for that file with hunk staging armed" 0 "the chord was never sent: the panel had not rendered its file row in ${ROWWAIT}s (pan0.xml), and a chord sent into a list that holds only Refresh invokes a null action and can open nothing"
fi
# THE BLOCK KEYS BELONG TO THE PANE, SO THEY ARE NOT SENT WHEN THE PANE IS NOT THERE. Run 50792902840's chord was never
# sent (PANEL-ROUTE NO-SIGNAL), and these two lines ran anyway: with no pane, Enter acted on the panel's selected row -
# the file's own row - whose action stages the WHOLE file. PANEL-STAGE then read "line 3 FIRST x1, line 25 SECOND x1" and
# the run looked like the panel path staging two hunks where the palette path staged one. It was a row that sent a key
# into a screen it had not checked, and the product had done nothing.
ARMED1=0; pane_armed pane1 && ARMED1=1
if [ "$ARMED1" = 1 ]; then
  key n; sleep 1; shot r11a-block1     # the view lands on the first change block
  key enter; sleep 5; shot r11a-staged1
fi
# The stage itself, read off the index before any commit exists to confuse it with.
S1_FIRST=$(cached_has "line 3 FIRST"); S1_SECOND=$(cached_has "line 25 SECOND")
if [ "$ARMED1" = 1 ]; then
  res PANEL-STAGE "Enter on the block under the view stages that hunk into the index (read before any commit)" \
    $([ "$S1_FIRST" -ge 1 ] && [ "$S1_SECOND" -eq 0 ] && echo 1 || echo 0) \
    "git diff --cached has 'line 3 FIRST' x$S1_FIRST, 'line 25 SECOND' x$S1_SECOND"
else
  resn PANEL-STAGE "Enter on the block under the view stages that hunk into the index (read before any commit)" 0 \
    "not reached: the staging pane never opened (pane1.xml), so no block key was sent and nothing was staged. Enter into the panel instead would have acted on the file row and staged the whole file, which is the reading run 50792902840 produced and is not a verdict about the pane"
fi
key esc; sleep 2; dump afteresc1; shot r11a-after-esc1
# Commit what the index holds, from the panel's own row: Esc closed the pane and left focus in the panel with the
# selection still on the changed file's row, so k moves up to "Commit staged..." and Enter opens the message prompt.
# The palette route would work too - the global chord table (MainActivity.kt:1932) runs before the panel branch
# (:1992), so Ctrl+Shift+P is not swallowed by a focused panel. What IS swallowed while the panel or the tree has
# focus, and silently, is the chords gated on `focus == Focus.EDITOR`: the Alt block at :1971 (Alt+D diff view,
# Alt+G grep, Alt+Z wrap) and Ctrl+D/L, Ctrl+/, Ctrl+Enter, Ctrl+K, Ctrl+[/]. They do nothing at all, because :1996
# returns true for anything unhandled in those two focuses, so "not available here" looks the same as "broken".
# Esc's focus destination is NOT assumed here. In run 47631277682 this route wrote "k" and a newline into two.txt
# instead of committing, so the panel is re-opened the same way the palette route does it and the commit prompt has to
# be on screen BEFORE anything is typed. Typing into the wrong focus corrupts the fixture and hides the real result.
# THE PROMPT NEEDS THE ENTER, AND THIS ROW NEVER SENT ONE. It opened the panel, pressed j once and dumped, then asserted
# the commit prompt was on screen - which no build can satisfy, while the comment above it says Enter is what opens the
# message prompt. The row is found by its own label now, read back out of the app's panel-key log one press at a time
# (panel_goto), because counting presses was an assumption about the list's shape and the list did not keep it: run
# 50773545175 pressed k,k,k,j and the app logged "sel=1->1 of 10 'Refresh' -> act". Only when the app says the selection
# is on 'Commit staged...' is Enter sent, and then the screen is read. A panel whose log never names that row is the
# harness's problem and reports NO-SIGNAL naming the last line, not a red about the product.
if [ "$ARMED1" = 1 ]; then
panel_git
REACHED1=0
panel_goto 'Commit staged' && REACHED1=1
if [ "$REACHED1" = 0 ]; then
  resn PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
    "$PANEL_GOTO_WHY, so no Enter was sent into the panel and nothing was committed; the panel's own rows were on screen before the navigation"
  resn R11A-PANEL "panel route: the commit takes only the hunk under the view and the other hunk stays in the working tree" 0 \
    "nothing was committed: $PANEL_GOTO_WHY. HEAD:two.txt has 'line 3 FIRST' x$(commit_has "line 3 FIRST"), 'line 25 SECOND' x$(commit_has "line 25 SECOND"); the file on disk still has 'line 25 SECOND' x$(work_has "line 25 SECOND")"
  [ "$EXPECT" = stub ] && resn R11A-CTL-PANEL "control: on the stub build the panel row must be RED (whole-file staging takes both hunks)" 0 "the row above measured nothing, so this control says nothing: $PANEL_GOTO_WHY"
else
# THE HINT IS NOT A SELECTION READING, AND THE PRECONDITION BUILT ON IT IS WITHDRAWN. Every file row paints its own hint -
# MainActivity.kt:2036-2037 at this tip: (if (c.isStaged) "Enter unstages the file" else "Enter stages the file") +
# "   Ctrl+Enter: one hunk" - and the "Commit staged..." row paints an empty one, so the file row's hint is on screen
# whenever a file row is rendered, selected or not. Run 50735754406 measured what the old precondition cost: commitpre1.xml
# carried "Enter stages the file" and commitrow1.xml then carried "Commit message" once, so the prompt HAD opened while the
# hint the row was gating on was still on screen - the row wrote NO-SIGNAL over a PASS it had just measured.
# So the precondition is gone. The prompt's presence is the verdict, and NO-SIGNAL is kept only for the case a dump can
# actually distinguish: the panel's own rows not being on screen at all.
dump commitpre1; shot r11a-commitpre1
markl; key enter; sleep 3; dump commitrow1; shot r11a-commitrow1
PROMPT1=$(has 'Commit message' commitrow1 && echo 1 || echo 0)
PANEL1=$(has 'Commit staged' commitrow1 && echo 1 || echo 0)
KEY1=$(panel_key_line "$LOGMARK")
# A MISSING LINE IS NOW THE APP'S FACT, NOT THE RUN'S. The fixer added a build test that fails when any path out
# of panelKey returns without logging, so the line's absence is a defect in the product: this row reds on it.
# NO-SIGNAL is kept for the one case that really is "could not measure" - a logcat this row never got at all.
if [ ! -s "$OUT/logcat-full.txt" ]; then
  resn PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
    "logcat-full.txt is missing or empty, so this row could not read the app's log at all and cannot say which row the Enter acted on; nothing was measured"
elif [ -z "$KEY1" ]; then
  res PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
    "the app logged no 'panel key' line for the Enter (logcat-full.txt after line $LOGMARK), so the panel cannot say which row the key acted on; the panel's own rows were on screen before it: $PANEL1 (commitrow1.xml, frame r11a-commitrow1.png, commitpre1.xml for the screen before the Enter)"
elif printf '%s' "$KEY1" | grep -q -- '-> none'; then
  resn PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
    "the key reached the panel and the panel had no action for the selected row: $KEY1 (the list was still loading, or the selection was on a row with no action). The prompt on screen afterwards: $PROMPT1 (commitrow1.xml, frame r11a-commitrow1.png)"
elif printf '%s' "$KEY1" | grep -q 'Commit staged'; then
  if [ "$PROMPT1" = 1 ]; then
    res PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" \
      1 "frame r11a-commitrow1.png; the key acted on the commit row: $KEY1; commit prompt in dump: yes; the screen before Enter is commitpre1.xml"
  else
    res PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
      "the key acted on the commit row - $KEY1 - and no commit prompt opened (commitrow1.xml, frame r11a-commitrow1.png); the screen before the Enter is commitpre1.xml"
  fi
else
  res PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
    "the key acted on a different row, not on 'Commit staged...': $KEY1 (commitrow1.xml, frame r11a-commitrow1.png)"
fi
[ "$PROMPT1" = 1 ] && { txt "r11a panel hunk"; key enter; sleep 6; }
shot r11a-committed1
C1_FIRST=$(commit_has "line 3 FIRST"); C1_SECOND=$(commit_has "line 25 SECOND"); W1_SECOND=$(work_has "line 25 SECOND")
FIX1=0; [ "$C1_FIRST" -ge 1 ] && [ "$C1_SECOND" -eq 0 ] && [ "$W1_SECOND" -ge 1 ] && FIX1=1
E1="HEAD:two.txt has 'line 3 FIRST' x$C1_FIRST, 'line 25 SECOND' x$C1_SECOND; the file on disk still has 'line 25 SECOND' x$W1_SECOND; commits $(commits)"
res R11A-PANEL "panel route: the commit takes only the hunk under the view and the other hunk stays in the working tree" $FIX1 "$E1"
if [ "$EXPECT" = stub ]; then
  res R11A-CTL-PANEL "control: on the stub build the panel row must be RED (whole-file staging takes both hunks)" $([ "$FIX1" = 0 ] && echo 1 || echo 0) "the row above must read FAIL here; $E1"
fi

fi
else
  resn PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" 0 \
    "not reached: no hunk was staged, because the staging pane never opened (pane1.xml), so this row would be asking the panel to commit an empty index"
  resn R11A-PANEL "panel route: the commit takes only the hunk under the view and the other hunk stays in the working tree" 0 \
    "not reached: nothing was staged, so there was nothing to commit; HEAD:two.txt has 'line 3 FIRST' x$(commit_has "line 3 FIRST"), 'line 25 SECOND' x$(commit_has "line 25 SECOND")"
  [ "$EXPECT" = stub ] && resn R11A-CTL-PANEL "control: on the stub build the panel row must be RED (whole-file staging takes both hunks)" 0 "the row above measured nothing, so this control says nothing: no hunk was staged"
fi

# ===== route 3: discard one change from the pane, and leave the other one in the file =====
# D arms the block under the view and a second D discards it, so a stray key cannot destroy work. The row reads the
# file on the server, not the footer: a footer saying "discarded" is not evidence that only one change went.
make_fixture
HUNKS3=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
res_srv FIXTURE3 "the fixture is rebuilt for the discard route (two hunks again)" $([ "$HUNKS3" = 2 ] && echo 1 || echo 0) "git diff -U0 shows $HUNKS3 hunks"
# THE ROUTE MUST NOT OPEN THE PANE FROM THE PANEL'S REMEMBERED LIST. make_fixture builds a NEW repo, so the index is
# clean and two.txt carries two unstaged hunks - but the app's list is the one it read before this run's panel route
# staged a hunk, and openHunkDiff(c.path, c.isStaged) opens the view for THAT flag. Run 50773545175's discard arm
# therefore opened the UNSTAGE view of a file with nothing staged and read "No changes vs HEAD": the fixture was right
# and the app was looking at its own memory. The panel's own Refresh row is the affordance that reads the status again
# (MainActivity.kt:2013, PanelRow("Refresh") { gitTick++ }), so this arm presses it - three k's clamp the selection at
# the top row, the clamp the commit rows already rely on - and then waits for the row to come back in its UNSTAGED form
# before the chord. Only a row offering "Enter stages the file" can open the working-tree view this route measures, and
# a panel that never shows it says so instead of sending the chord into a view that is already empty.
panel_git
READY3=0
if panel_goto 'Refresh'; then
  key enter; sleep 2                 # the Refresh row reads the status again, so the list is not the remembered one
  if wait_panel_row pp3 row_unstaged && panel_goto 'two.txt'; then READY3=1; fi
fi
if [ "$READY3" = 0 ]; then
  resn DISCARD-ROUTE "Ctrl+Enter on the panel row opens the pane that offers the discard key" 0 \
    "the panel never showed the fixture file as an UNSTAGED row: pp3.xml, dumped every 2s for ${ROWWAIT}s after Refresh, and no chord was sent. The pane this route would otherwise open is the unstage view of a file with nothing staged - run 50773545175's empty pane - so sending it would measure nothing. The file still holds both changes ('line 3 FIRST' x$(work_has "line 3 FIRST"), 'line 25 SECOND' x$(work_has "line 25 SECOND"))"
  resn R11A-DISCARD "discard route: D twice throws away the block under the view and leaves the other change in the file" 0 \
    "nothing was sent: the panel never showed the file as an unstaged row in ${ROWWAIT}s (pp3.xml), so D was not measured. The file still holds both changes ('line 3 FIRST' x$(work_has "line 3 FIRST"), 'line 25 SECOND' x$(work_has "line 25 SECOND"))"
else
centry                              # the selection is already on the file's own row: panel_goto put it there
wait_pane pane3 || true; shot r11a-pane-discard
# THE TEST IS THE PANE OPENING, WHICH IS WHAT THIS ROW'S OWN TITLE SAYS. It used to red on a hint string, 'D discards
# it', that this build's pane does not print where the row looks for it: run 50730698302 read FAIL while the frame
# showed the pane open and R11A-DISCARD then discarded the block through it. A row whose title is about the pane and
# whose test is about a hint is a row whose text is not its test, so the hint is now evidence and the pane is the verdict.
res DISCARD-ROUTE "Ctrl+Enter on the panel row opens the pane that offers the discard key" $(pane_armed pane3 && echo 1 || echo 0) "frame r11a-pane-discard.png; staging pane in dump: $(has 'stage a hunk' pane3 && echo yes || echo no), the staged pane's own title 'unstage a hunk' in dump: $(has 'unstage a hunk' pane3 && echo yes || echo no) (a pane that carries both is not this row's pane), after ${PANEWAIT}s; the discard hint 'D discards it' in dump: $(has 'D discards it' pane3 && echo yes || echo no)"
# THE PANE MUST HAVE SOMETHING IN IT BEFORE THE KEYS GO IN. Run 50760920912 opened the UNSTAGE view of a file with
# nothing staged - its own frame reads "two.txt  unstage a hunk   working tree vs HEAD   No changes vs HEAD" - and the
# n and the two D presses then acted on an empty pane. The file kept both changes and the row wrote a red about the
# discard, which is the one thing that had not been measured. An empty pane is NO-SIGNAL: it says nothing about whether
# D works, and the cell now carries what the pane said instead of only what the file ended up as.
if has 'No changes vs HEAD' pane3; then
  resn R11A-DISCARD "discard route: D twice throws away the block under the view and leaves the other change in the file" 0 \
    "the pane opened with nothing in it: pane3.xml reads 'No changes vs HEAD' (frame r11a-pane-discard.png), so there was no block under the view and no key was sent. The file still holds both changes ('line 3 FIRST' x$(work_has "line 3 FIRST"), 'line 25 SECOND' x$(work_has "line 25 SECOND")), which is what an empty pane leaves behind and not a verdict about D"
else
key n; sleep 1
key d; sleep 1; shot r11a-discard-armed
key d; sleep 5; shot r11a-discarded
D3_FIRST=$(work_has "line 3 FIRST"); D3_SECOND=$(work_has "line 25 SECOND")
res R11A-DISCARD "discard route: D twice throws away the block under the view and leaves the other change in the file" \
  $([ "$D3_FIRST" -eq 0 ] && [ "$D3_SECOND" -ge 1 ] && echo 1 || echo 0) \
  "the file on disk has 'line 3 FIRST' x$D3_FIRST, 'line 25 SECOND' x$D3_SECOND; commits $(commits); the pane before the keys was the staging view with its blocks (pane3.xml, frame r11a-discard-armed.png shows the armed block)"
fi
fi
key esc; sleep 1

# ===== route 2: the git palette, same chord, and the SECOND block, so the anchor has to follow the view =====
make_fixture
HUNKS2=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
res_srv FIXTURE2 "the fixture is rebuilt for the palette route (two hunks again)" $([ "$HUNKS2" = 2 ] && echo 1 || echo 0) "git diff -U0 shows $HUNKS2 hunks"
cshift g; sleep 4; dump pal0; shot r11a-palette
# THE PALETTE'S OWN ROW COUNT DECIDES WHETHER THIS ROW MAY JUDGE AT ALL. Run 52011133547: the app's log said
# `palette key code=66 action=0 mode=GIT rows=0 index=0` and then `palette enter mode=GIT index=0 of 0 row=<none>
# reason=no-row-at-index`, the palette had opened on a Git panel with no entries, and this row wrote FAIL about a row that did
# not exist. lib/palette_rows.inc.sh tells the states apart: no rows at all is NO-SIGNAL naming mode=GIT rows=0, rows without
# this entry is the FAIL this row exists for, and a dump that was not written is NO-SIGNAL naming the dump.
PALLOG="${OUT:-}/logcat-full.txt"
PDOK=0; [ -s "${OUT:-}/pal0.xml" ] && PDOK=1
P_ROWS=$(palette_rows_count "$PALLOG" GIT)
P_FEAT="the git palette's row is a real unstaged porcelain entry for two.txt, not the text of git's stderr"
P_EV="frame r11a-palette.png; palette rows read from the log: ${P_ROWS:-none}; git stderr in the dump: $(has 'unable to access' pal0 && echo yes || echo no)"
P_V=$(palette_verdict "$P_ROWS" pal0.xml GIT "$PDOK" "$(entry_ok pal0 && echo 1 || echo 0)" "$REMOTE_OK" "$REMOTE_WHY")
case "$P_V" in
  ok)         res PALETTE-ENTRY "$P_FEAT" 1 "$P_EV" ;;
  fail:*)     res PALETTE-ENTRY "$P_FEAT" 0 "${P_V#fail:}; $P_EV" ;;
  nosignal:*) resn PALETTE-ENTRY "$P_FEAT" 0 "${P_V#nosignal:}; $P_EV" ;;
esac
centry
wait_pane pane2 || true; shot r11a-pane-palette
# THE SAME GATE ON THE PANE, for the same reason: with no row in the palette, Ctrl+Enter had nothing to open, and a FAIL
# there would report the route as broken when the route was never entered.
P2DOK=0; [ -s "${OUT:-}/pane2.xml" ] && P2DOK=1
P2_V=$(palette_verdict "$P_ROWS" pane2.xml GIT "$P2DOK" "$(pane_armed pane2 && echo 1 || echo 0)" "$REMOTE_OK" "$REMOTE_WHY")
P2_FEAT="Ctrl+Enter on the palette row opens the diff route for that file with hunk staging armed"
P2_EV="frame r11a-pane-palette.png; palette rows read from the log: ${P_ROWS:-none}; staging pane in dump: $(has 'stage a hunk' pane2 && echo yes || echo no), the staged pane's own title 'unstage a hunk' in dump: $(has 'unstage a hunk' pane2 && echo yes || echo no) (a pane that carries both is not this row's pane), after ${PANEWAIT}s"
case "$P2_V" in
  ok)         res PALETTE-ROUTE "$P2_FEAT" 1 "$P2_EV" ;;
  fail:*)     res PALETTE-ROUTE "$P2_FEAT" 0 "${P2_V#fail:}; $P2_EV" ;;
  nosignal:*) resn PALETTE-ROUTE "$P2_FEAT" 0 "${P2_V#nosignal:}; $P2_EV" ;;
esac
# THE SAME GATE AS ROUTE 1, for the same reason: a block key sent without the pane lands on the panel's file row, whose
# action stages the whole file, and the row then reads a staging it did not ask for.
ARMED2=0; pane_armed pane2 && ARMED2=1
if [ "$ARMED2" = 1 ]; then
key n; sleep 1; key n; sleep 1; shot r11a-block2   # the view lands on the SECOND change block
key enter; sleep 5; shot r11a-staged2
S2_FIRST=$(cached_has "line 3 FIRST"); S2_SECOND=$(cached_has "line 25 SECOND")
res PALETTE-STAGE "Enter on the SECOND block stages the second hunk alone into the index (read before any commit)" \
  $([ "$S2_SECOND" -ge 1 ] && [ "$S2_FIRST" -eq 0 ] && echo 1 || echo 0) \
  "git diff --cached has 'line 25 SECOND' x$S2_SECOND, 'line 3 FIRST' x$S2_FIRST"
key esc; sleep 2; dump afteresc2; shot r11a-after-esc2
# Ctrl+Enter left focus in the editor, so the panel opens from the palette; row 1 is "Commit staged...".
panel_git
REACHED2=0
panel_goto 'Commit staged' && REACHED2=1
if [ "$REACHED2" = 0 ]; then
  resn PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
    "$PANEL_GOTO_WHY, so no Enter was sent into the panel and nothing was committed"
  resn R11A-PALETTE "palette route: the block under the view is the one staged, and it is the second block, not the first" 0 \
    "nothing was committed: $PANEL_GOTO_WHY. HEAD:two.txt has 'line 25 SECOND' x$(commit_has "line 25 SECOND"), 'line 3 FIRST' x$(commit_has "line 3 FIRST"); the file on disk still has 'line 3 FIRST' x$(work_has "line 3 FIRST")"
else
# THE SAME WITHDRAWAL HERE, for the reason the panel route states: the file row's hint is painted on every file row, so it
# cannot say where the selection is. What this row can say is whether the prompt opened; run 50735754406 measured that it
# did not, and that the screen did not change at all across the Enter (commitpre2.xml and commitrow2.xml are
# byte-identical), which is a red about this route rather than a NO-SIGNAL.
dump commitpre2; shot r11a-commitpre2
markl; key enter; sleep 3; dump commitrow2; shot r11a-commitrow2
PROMPT2=$(has 'Commit message' commitrow2 && echo 1 || echo 0)
PANEL2=$(has 'Commit staged' commitrow2 && echo 1 || echo 0)
KEY2=$(panel_key_line "$LOGMARK")
# A MISSING LINE IS NOW THE APP'S FACT, NOT THE RUN'S. The fixer added a build test that fails when any path out
# of panelKey returns without logging, so the line's absence is a defect in the product: this row reds on it.
# NO-SIGNAL is kept for the one case that really is "could not measure" - a logcat this row never got at all.
if [ ! -s "$OUT/logcat-full.txt" ]; then
  resn PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
    "logcat-full.txt is missing or empty, so this row could not read the app's log at all and cannot say which row the Enter acted on; nothing was measured"
elif [ -z "$KEY2" ]; then
  res PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
    "the app logged no 'panel key' line for the Enter (logcat-full.txt after line $LOGMARK), so the panel cannot say which row the key acted on; the panel's own rows were on screen before it: $PANEL2 (commitrow2.xml, frame r11a-commitrow2.png, commitpre2.xml for the screen before the Enter)"
elif printf '%s' "$KEY2" | grep -q -- '-> none'; then
  resn PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
    "the key reached the panel and the panel had no action for the selected row: $KEY2 (the list was still loading, or the selection was on a row with no action). The prompt on screen afterwards: $PROMPT2 (commitrow2.xml, frame r11a-commitrow2.png)"
elif printf '%s' "$KEY2" | grep -q 'Commit staged'; then
  if [ "$PROMPT2" = 1 ]; then
    res PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" \
      1 "frame r11a-commitrow2.png; the key acted on the commit row: $KEY2; commit prompt in dump: yes; the screen before Enter is commitpre2.xml"
  else
    res PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
      "the key acted on the commit row - $KEY2 - and no commit prompt opened (commitrow2.xml, frame r11a-commitrow2.png); the screen before the Enter is commitpre2.xml"
  fi
else
  res PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
    "the key acted on a different row, not on 'Commit staged...': $KEY2 (commitrow2.xml, frame r11a-commitrow2.png)"
fi
[ "$PROMPT2" = 1 ] && { txt "r11a palette hunk"; key enter; sleep 6; }
shot r11a-committed2
C2_FIRST=$(commit_has "line 3 FIRST"); C2_SECOND=$(commit_has "line 25 SECOND"); W2_FIRST=$(work_has "line 3 FIRST")
FIX2=0; [ "$C2_SECOND" -ge 1 ] && [ "$C2_FIRST" -eq 0 ] && [ "$W2_FIRST" -ge 1 ] && FIX2=1
E2="HEAD:two.txt has 'line 25 SECOND' x$C2_SECOND, 'line 3 FIRST' x$C2_FIRST; the file on disk still has 'line 3 FIRST' x$W2_FIRST"
res R11A-PALETTE "palette route: the block under the view is the one staged, and it is the second block, not the first" $FIX2 "$E2"
fi
if [ "$EXPECT" = stub ]; then
  res R11A-CTL-PALETTE "control: on the stub build the palette row must be RED (the second block cannot be staged alone)" $([ "$FIX2" = 0 ] && echo 1 || echo 0) "the row above must read FAIL here; $E2"
fi
else
  resn PALETTE-STAGE "Enter on the SECOND block stages the second hunk alone into the index (read before any commit)" 0 \
    "not reached: the staging pane never opened (pane2.xml), so no block key was sent and nothing was staged"
  resn PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" 0 \
    "not reached: no hunk was staged, because the staging pane never opened (pane2.xml), so this row would be asking the panel to commit an empty index"
  resn R11A-PALETTE "palette route: the block under the view is the one staged, and it is the second block, not the first" 0 \
    "not reached: nothing was staged, so there was nothing to commit; HEAD:two.txt has 'line 25 SECOND' x$(commit_has "line 25 SECOND"), 'line 3 FIRST' x$(commit_has "line 3 FIRST")"
  [ "$EXPECT" = stub ] && resn R11A-CTL-PALETTE "control: on the stub build the palette row must be RED (the second block cannot be staged alone)" 0 "the row above measured nothing, so this control says nothing: no hunk was staged"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
if [ "$EXPECT" = stub ]; then
  # The control run is supposed to show the feature rows red; it is green only when both control rows held.
  BAD=$(grep -E '\| R11A-CTL-[A-Z]+ \|.*\| FAIL \|' "$OUT/results.md" | wc -l)
  # And the route must reach the feature on THIS build too. "Red" is also what a row that never opened the pane
  # produces, so a control row must never be satisfied by a broken route: every row up to and including the pane
  # check has to PASS here, and only the staging outcome may differ between the two builds.
  ROUTE=$(grep -E '\| (FIXTURE|FIXTURE2|FIXTURE3|R11A-KEY|R11A-SSH|PANEL-ENTRY|PANEL-ROUTE|PALETTE-ENTRY|PALETTE-ROUTE|PANEL-COMMIT-ROW|PALETTE-COMMIT-ROW|DISCARD-ROUTE) \|.*\| FAIL \|' "$OUT/results.md" | wc -l)
  echo "route rows that must have passed on the control build: $ROUTE"
  BAD=$((BAD + ROUTE))
else
  BAD=$(grep -c '| FAIL |' "$OUT/results.md")
fi
echo "rows that must not have failed: $BAD"
[ "$BAD" = 0 ]
