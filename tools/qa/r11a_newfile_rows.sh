#!/usr/bin/env bash
# KeyPort R11a new-file rows: a file that is in neither the index nor HEAD can be staged from its diff pane.
# Usage: r11a_newfile_rows.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner (qa@10.0.2.2, never the user's VPS) and owns its fixture at /home/qa/r11a-new.
#
# WHY THESE ROWS EXIST. `git diff -U0 -- path` answers with nothing for an untracked file, so the diff pane's block list
# is empty, the anchor lookup returns null, and Enter and D both answer "no unstaged hunk at line N". The one file whose
# whole content is new was the one file that could not be staged a block at a time; the only route left was Stage All,
# which stages everything in the tree. The pane now runs `git add -N` on the press, and undoes it if the press fails.
#
# THE ROUTE IS THE PANEL'S, NOT THE READ-ONLY VIEW'S. `Git: Diff View (working tree vs HEAD)` opens a pane with no
# staging at all - Enter there does nothing on any build - so a row that presses it measures the wrong pane and comes
# back red about the product. These rows open the git panel, step to the one changed file's row and press Ctrl+Enter,
# which is the chord that opens the hunk pane (MainActivity.kt:2035). Every row also counts the pane's own title
# ("stage a hunk") in its dump, so landing on the read-only pane fails the row instead of passing it by accident.
#
# ONE CHANGE AT A TIME. The panel lists the tree's changes in git's order, so with two files present "j j" lands on
# whichever git names first. Each row therefore creates its file just before it opens the panel and removes it after,
# and the row asserts the panel's row for that file is the one it stepped onto.
#
# THE RED EACH ROW NAMES.
#   R11A-NEW-STAGE   red without the intent-to-add step: the index stays empty and the file is not staged.
#   R11A-NEW-LIST   red if the panel's list never carries a file that was created just before it opened, even after the
#                    panel's own Refresh row took a press: every row below reaches its file through that list, and the two
#                    dumps either side of the Refresh are the evidence. It does not assert WHEN the list should re-read -
#                    it reports which read carried the row, so a list that needs a Refresh passes and says so.
#   R11A-NEW-REOPEN  red if `-N` left state behind: the index still holds exactly the file's bytes and the file on disk
#                    is untouched after a second open of the same pane.
#   R11A-NEW-DISCARD red if a single D removes the file: the first press must only arm, and the footer must name the
#                    file it would delete.
#   R11A-NEW-CTL     the control: a file whose only change is its mode has no line blocks at all, so the same Enter must
#                    leave the index exactly as it was - no staged path, mode still 100644. An implementation that
#                    stages "whatever is under the view" fails here and nowhere else.
#
# Every verdict is read from the SERVER repo (git cat-file -p :path, git status --porcelain, the file on disk), never
# from the pane's footer: a footer that says "staged" is not evidence that anything was staged.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump
# was never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only.

ROWS="R11A-NEW-START R11A-NEW-STAGE R11A-NEW-LIST R11A-NEW-REOPEN R11A-NEW-DISCARD R11A-NEW-CTL"
PROBE_ROWS="ENV-KVM ENV-ADB ENV-SSHD"   # this script needs the runner's sshd, so it invokes three probes
ALL_ROWS="$PROBE_ROWS $ROWS"

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-r11a-newfile-out}; PKG=app.keyport.ide
REPO=/home/qa/r11a-new

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"       # _anr_tap_text, which tapt() taps through
. "$(dirname "$0")/lib/screen.inc.sh"    # screen/texts/status/tapt/cnt - the three lib/ready.inc.sh
                                         # names as its caller's contract, in one place rather than two copies
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"      # resn: the one shared NO-SIGNAL emitter, not a local copy
. "$(dirname "$0")/lib/sshkey.inc.sh"    # the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"     # ensure_panel/ensure_hidden: the terminal panel is a toggle, so read it
. "$(dirname "$0")/lib/env_precondition.inc.sh"
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
env_precondition kvm adb sshd || { kill $LCPID 2>/dev/null; exit 2; }

CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; kc $CTRL "$k"; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; kc $CTRL $SHIFT "$k"; }
centry(){ local k; k=$(keycode_checked enter) || exit 2; kc $CTRL "$k"; }
alt()   { local k; k=$(keycode_checked "$1") || exit 2; kc $ALT "$k"; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; sleep 1; }
alive() { adb shell pidof $PKG >/dev/null; }
palcmd(){ cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { local i; for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }

has() { grep -q "$1" "$OUT/$2.xml"; }
rowdump() { # id dumpname what
  local id=$1 name=$2 what=$3 t
  dump_row "$id"
  if t=$(screen "$name"); then printf '%s\n' "$t"; return 0; fi
  resx "$id" "$what" "$name" "$(dump_reason)"
  return 1; }
resx() { # id what dumpname reason -> the screen was never obtained
  local r=INVALID
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | INVALID: the dump $3 could not be certified - $4 |" >> "$OUT/results.md"; echo "$1 $r $3 $4"; row_window_close; }

# SERVER-SIDE READERS. Counts are `grep -o ... | wc -l` on the matched text, never `grep -c` on a stream that is one
# line: a count that cannot tell 0 from 1 makes every row that uses it unable to fail.
srv() { sudo -u qa git -C "$REPO" "$@" 2>/dev/null; }
cached_names() { srv diff --cached --name-only | tr -d '\r' | grep -o '^[^[:space:]]\+' | sort -u; }
cached_has() { srv diff --cached --name-only | grep -o -- "$1" | wc -l; }
exists() { sudo -u qa test -f "$REPO/$1" && echo 1 || echo 0; }
work_has() { sudo -u qa cat "$REPO/$1" 2>/dev/null | grep -o -- "$2" | wc -l; }
mode_of() { srv ls-files -s -- "$1" | tr -d '\r' | cut -c1-6; }
status_of() { srv status --porcelain -- "$1" | tr -d '\r' | sed -n '1p'; }
index_is() { # path, expect-file-name: the index blob compared BYTE FOR BYTE against a file this row wrote
  srv cat-file -p ":$1" > "$OUT/actual-$1" 2>/dev/null
  cmp -s "$OUT/expect-$2" "$OUT/actual-$1" && echo 1 || echo 0
}
expect() { local f=$1; shift; printf '%s\n' "$@" > "$OUT/expect-$f"; }
mkfile() { local f=$1; shift; printf '%s\n' "$@" | sudo -u qa tee "$REPO/$f" >/dev/null; }
rmfile() { sudo -u qa rm -f "$REPO/$1"; }

# THE FIXTURE. A fresh repo with one committed file, and the file each row needs created just before that row opens the
# panel - so the panel's first change row is always the file the row is about.
sudo -u qa bash -c "rm -rf $REPO && mkdir -p $REPO && cd $REPO && git init -q . && git config user.email qa@example.com && git config user.name qa && printf 'clean one\nclean two\n' > clean.txt && git add clean.txt && git commit -qm init" || true
# THE FIXTURE IS A SERVER ROW, AND IT IS WRITTEN LIKE ONE. Two defects met on this line the first time a run reached it
# (50735754406): res() gates on pidof, and FIXTURE runs before the app is installed, so the row read FAIL "app not
# running" for a condition that had passed; and its cell named clean.txt, a file in the server repo rather than one this
# run wrote, so the writer refused to let the row stand on it and turned it into a HARNESS note. res_srv is the writer
# for a row whose subject is the server, and the readings go to fixture.txt in the artifact.
# AND THE CELL NAMES NO BARE FILENAME AT ALL (run 50747346124): naming clean.txt in the cell was the second half of the
# same refusal - the writer reads every token with a known extension as a file this run should have written, and a server
# file is never one. So the cell states the readings and names fixture.txt, which this run does write, and the file it
# read is named inside that file rather than in the cell.
FIX=$(srv ls-files | grep -o 'clean.txt' | wc -l)
CACHED=$(cached_names | wc -l)
printf 'repo %s: clean.txt tracked -> %s; paths in the index -> %s\n' "$REPO" "$FIX" "$CACHED" > "$OUT/fixture.txt"
res_srv FIXTURE "the fixture is a fresh repo with one committed file and no other change" \
  $([ "$FIX" = 1 ] && [ "$CACHED" = 0 ] && echo 1 || echo 0) \
  "repo $REPO: the one tracked file -> $FIX; paths in the index -> $CACHED (fixture.txt)"

# THE APK IS INSTALLED HERE BECAUSE NOTHING ELSE DOES IT. qa-multi.yml runs each job as
# `bash tools/qa/<script> apk/app-debug.apk`, so the install is the script's own step: r11a_hunk_rows.sh has done it since it
# was written and these two never did. On run 50753154332 the emulator therefore had no app, am start failed silently inside
# fresh(), and the cold start spent 90s over 25 dumps reporting "the app never reached the editor" - the fixture's absence,
# written in the language of a product failure, on both jobs while the hunk job in the same dispatch ran fine.
adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }

# Landscape, the same phone the screenshot tests use, no soft keyboard over the frames.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2

# The app's key, authorized on the throwaway sshd, and the shell the remote git commands ride on.
# ---- THE COLD START PROVES IT RAN, BEFORE ANY ROW READS A SCREEN. fresh() calls texts() and tapt() on its own paths
# ---- (dismiss_welcome, the ANR retry) and its col() reads status(); a driver missing any of them gets "command not
# ---- found" and carries on. So the three are required to exist, then exercised here: texts and status on the boot
# ---- dump, dismiss_welcome through the lib's own path, and tapt on a node that is on screen.
FRESHRC=0; fresh clear || FRESHRC=1
MISSING_FN=""
for fn in texts tapt status txt ctrl; do declare -F "$fn" >/dev/null || MISSING_FN="$MISSING_FN $fn"; done
dismiss_welcome boot || true
texts boot >/dev/null 2>&1; ST=$(status boot)
BOOTTAP=0; tapt boottap 'Ln [0-9]+, Col' >/dev/null 2>&1 || BOOTTAP=1
ST2=$(status boottap)
res R11A-NEW-START "the cold start reached the editor, and the helpers its paths call all ran" \
  $([ "$FRESHRC" = 0 ] && [ -z "$MISSING_FN" ] && [ -n "$ST" ] && [ "$BOOTTAP" = 0 ] && echo 1 || echo 0) \
  "fresh clear rc=$FRESHRC (iterations $FRESH_ITERATIONS, ${FRESH_SECONDS}s); helpers undefined:[$MISSING_FN] (empty is what this row needs); status on the boot dump: '$ST'; tapt found and tapped a node=$([ "$BOOTTAP" = 0 ] && echo yes || echo no), status after the tap: '$ST2'; boot.xml boottap.xml"

sshkey_authorize; PUB="$SSHKEY_PUB"   # the app is already up from the cold start above; one clear is enough
res R11A-NEW-KEY "the app generated an ssh key for the test server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
SSHOK=0; logwait_new "KeyPort : ssh: shell open" 30 || SSHOK=1
res R11A-NEW-SSH "ssh to the test server opens a shell (prerequisite: every git command here runs over it)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
line exit; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2

# Open a file from the server through the app's own browser, so the remote working folder is the fixture repo.
CDONE=0
# The panel route: open the git panel, step past "Refresh" and "Commit staged..." onto the one change, Ctrl+Enter.
# THE PANEL'S OWN ROW BEFORE THE CHORD, for the reason lib/panel.inc.sh states at wait_panel_row: the first open of a
# run composes "Refresh" and nothing else until its status read returns, and a chord sent then invokes a null action, so
# the pane never opens and every row downstream of it reads a screen it never had. The predicate is this script's own:
# a file row is on screen when its hint line is.
pane_row_ready() { has 'Enter stages the file' "$1" || has 'Enter unstages the file' "$1"; }
# THE ROW IS FOUND BY THE LABEL THE APP NAMES, NOT BY TWO j PRESSES. "key j; key j" assumed the list was
# [Refresh, Commit staged..., file...]; on this build it is not, and the chord then went to whatever row the presses
# landed on, so the pane never opened and the row red the product for a key that never reached a pane (run 50792902840:
# R11A-NEW-REOPEN, R11A-NEW-DISCARD and R11A-PART-MODE all read "staging pane x0"). panel_goto lives in
# lib/panel.inc.sh with the other panel readers, and the file's own name is what it looks for.
# A ROW IS NOT A NAME ON THE SCREEN. openfile leaves the file's own tab on screen, so a dump that greps for the name finds
# the tab and reports a row that is not there - the hole that let run 50801800230 say "mode.sh IS in pp-row.xml" about a
# panel that listed another file. A row's label is the git code and the path ("  ?? doomed.txt", "+ M  x.py"), so the name
# has to be preceded by whitespace to count here; a tab's title is the bare name.
panel_row_node() { # dumpname file -> how many nodes carry that name as a panel row rather than as a tab title
  local pat; pat=$(printf '%s' "$2" | sed 's/\./\\./g')
  grep -o "text=\"[^\"]*[[:space:]]$pat\"" "$OUT/$1.xml" 2>/dev/null | wc -l
}
# THE LIST MAY BE ONE OPEN OLD, AND THE ROW MEASURES IT RATHER THAN ASSUMING EITHER ANSWER. GitPanel keeps its status list
# in a remember and re-reads it when its Refresh row runs (see lib/panel.inc.sh:panel_refresh), so a file created after the
# list was read may not be in it. The route therefore reads the list twice - as the panel opens, and after pressing the
# panel's own Refresh - records which read carried the file's row, and only then steps the selection onto it. On
# 50801800230 the later rows created doomed.txt and mode.sh and the panel still listed the file from the open before; this
# is the reading that says whether a Refresh brings the new one in or the list never re-reads at all.
PANEL_LIST_BRANCH=""; PANEL_LIST_BEFORE=0; PANEL_LIST_AFTER=0; PANEL_LIST_WHY=""; PANEL_LIST_FILES=""
panel_pane() { # name : open the git panel and put the selection on the row for that file
  palcmd "View: Git Panel"; sleep 1
  wait_panel_row pp-row pane_row_ready || return 1
  dump pp-list-before; PANEL_LIST_BEFORE=$(panel_row_node pp-list-before "$1")
  # THE CELL MAY NAME ONLY THE DUMPS THIS RUN WROTE. pp-list-after exists only when the first read missed the row, and a
  # cell that names it on the branch where the row was already there points a reader at a file that was never written -
  # the same defect as the STAGE cell naming pane.xml, one step away from being rewritten NO-SIGNAL for its evidence.
  PANEL_LIST_FILES="pp-row.xml pp-list-before.xml"
  if panel_goto "$1"; then PANEL_LIST_BRANCH=before; return 0; fi
  PANEL_LIST_WHY="the list as the panel opened did not reach the row: $PANEL_GOTO_WHY"
  panel_refresh || PANEL_LIST_WHY="$PANEL_LIST_WHY; the refresh press: $PANEL_REFRESH_WHY"
  # THE STATUS READ IS THE PANEL'S OWN GIT CALL OVER SFTP, measured at six to eight seconds in run 50747346124, and the
  # old list stays on screen while it runs. Eight seconds is the wait, and the branch below says whether it was enough.
  sleep 8; dump pp-list-after; PANEL_LIST_AFTER=$(panel_row_node pp-list-after "$1"); PANEL_LIST_FILES="$PANEL_LIST_FILES pp-list-after.xml"
  if panel_goto "$1"; then PANEL_LIST_BRANCH=after; return 0; fi
  PANEL_LIST_BRANCH=absent
  PANEL_LIST_WHY="$PANEL_LIST_WHY; after the panel's own Refresh: $PANEL_GOTO_WHY"
  return 1; }

# ---- R11A-NEW-STAGE: open the new file, open its hunk pane, Enter on the block, and the INDEX must hold the file.
rmfile doomed.txt; rmfile newfile.txt
# THE FILE AND THE EXPECTATION COME FROM ONE LIST, BECAUSE THEY WERE TWO LISTS AND THEY DISAGREED. Run 50801800230 reded
# R11A-NEW-REOPEN and printed IDX=0 in R11A-NEW-STAGE's cell while the product had staged the file correctly: the fixture
# was written from three words ("new one" "new two" "new three") and the expectation was built from four, because the first
# of them reached expect() unquoted and split into new / one. index_is compares byte for byte, so the comparison could not
# be true on any build, and the row reded the app for its own construction. One array feeds both writers now, so a word
# with a space in it cannot split in one and not the other, and the expectation no longer depends on STAGE having run -
# REOPEN builds its own comparison from the same list.
NEWFILE_LINES=("new one" "new two" "new three")
mkfile newfile.txt "${NEWFILE_LINES[@]}"
expect newfile "${NEWFILE_LINES[@]}"
# THE DEVICE FOLDER THE PICKER ASKS FOR. openfile() defaults to kpproj under Documents, and every other row script
# creates it before it opens anything (accept_rows, arabic_ime_rows, breadcrumb_rows, clobber_rows, bracket_rows do the
# same mkdir). This one did not, so the picker entered Documents, found it empty, and the open was reported as a product
# refusal - the run's oopen1b dump carried "No items" and no kpproj row. The fixture the git panel reads is the remote
# repo this script builds over ssh; this is the local file the editor holds, and it carries the same two changes so the
# two readings agree.
adb shell mkdir -p /sdcard/Documents/kpproj >/dev/null 2>&1
printf 'line 1\nline 2\nline 3 FIRST\n' > /tmp/r11a_local_newfile.txt
seq 4 24 | sed 's/.*/line &/' >> /tmp/r11a_local_newfile.txt
printf 'line 25 SECOND\n' >> /tmp/r11a_local_newfile.txt
seq 26 30 | sed 's/.*/line &/' >> /tmp/r11a_local_newfile.txt
adb push /tmp/r11a_local_newfile.txt /sdcard/Documents/kpproj/newfile.txt >/dev/null 2>&1
openfile newfile.txt
PANE=0; panel_pane newfile.txt && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-NEW-STAGE st-pane "the hunk pane for the new file"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key n; sleep 1
  key enter; sleep 5
  key esc; sleep 2
  N=$(cached_has newfile.txt)
  IDX=$(index_is newfile.txt newfile)
  res R11A-NEW-STAGE "Enter on a new file's block stages it into the index" \
    $([ "$N" -ge 1 ] && [ "$IDX" = 1 ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
    "git diff --cached lists newfile.txt x$N (0 is the red this row removes: without the intent-to-add step the block list is empty and the press answers 'no unstaged hunk'); the index blob equals the expected ${#NEWFILE_LINES[@]} lines byte for byte=$IDX (the expectation and the file are written from one list - run 50801800230 built them from two and the row reded the app for it); the pane that opened is the staging pane ('stage a hunk' x$TITLE, 0 means the read-only view was opened instead); st-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-NEW-STAGE "the hunk pane for the new file" 0 "not reached: the panel route did not reach the file's row after the list was read twice - as the panel opened and again after its own Refresh row took a press ($PANEL_LIST_FILES; branch $PANEL_LIST_BRANCH) - so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

# ---- R11A-NEW-REOPEN: the pane opens on the same file again and the index still holds exactly the file's bytes, which
# ---- a half-added index would not. The file on disk must also be untouched.
openfile newfile.txt
PANE=0; panel_pane newfile.txt && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-NEW-REOPEN ro-pane "the hunk pane for the new file, opened again"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key esc; sleep 2
  IDX=$(index_is newfile.txt newfile); W=$(work_has newfile.txt 'new three')
  res R11A-NEW-REOPEN "the pane opens again on the new file and the index still holds exactly its bytes" \
    $([ "$IDX" = 1 ] && [ "$W" -ge 1 ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
      "after a second open of the same pane: the index blob still equals the expected ${#NEWFILE_LINES[@]} lines byte for byte=$IDX (built from the same list the file was written with, so this row no longer inherits STAGE's construction); the file on disk still has 'new three' x$W; staging pane x$TITLE; a half-added index would leave a blob that is not the file; ro-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-NEW-REOPEN "the hunk pane for the new file, opened again" 0 "not reached: the panel route did not reach the file's row after the list was read twice - as the panel opened and again after its own Refresh row took a press ($PANEL_LIST_FILES; branch $PANEL_LIST_BRANCH) - so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

# ---- R11A-NEW-DISCARD: a discard on a new file DELETES it, so one press must only arm and must name the file. The
# ---- second press removes it, and the file is then gone from the server.
rmfile newfile.txt
mkfile doomed.txt "doomed one" "doomed two"
openfile doomed.txt
PANE=0; panel_pane doomed.txt && PANE=1
# ---- R11A-NEW-LIST: the reading, taken at the open where it bit - the third of this run, with a file created just before.
LIST_TAIL=""
[ "$PANEL_LIST_BRANCH" = absent ] && LIST_TAIL=" - no press found it while the file exists on the server, so the panel did not list a file that is there: $PANEL_LIST_WHY"
res R11A-NEW-LIST "a file created just before the git panel opens is listed in it, or the panel's own Refresh brings it in" \
  $([ "$PANEL_LIST_BRANCH" != absent ] && echo 1 || echo 0) \
  "the file is on the server=$(exists doomed.txt); the panel's dump as it opened carried a row-shaped node for it x$PANEL_LIST_BEFORE and the dump after the panel's own Refresh x$PANEL_LIST_AFTER ($PANEL_LIST_FILES - a node counts as a row only when whitespace precedes the name, so the editor's own tab cannot stand in for one; pp-list-after.xml is absent on the branch where the row was already there, because no Refresh was pressed and no second dump was taken); the app's own key lines found the row on the '$PANEL_LIST_BRANCH' read; branch=$PANEL_LIST_BRANCH$LIST_TAIL"
if [ "$PANE" = 1 ] && Q=$(rowdump R11A-NEW-DISCARD dc-pane "the hunk pane for the file to discard"); then
  TITLE=$(cnt "$Q" 'stage a hunk')
  key n; sleep 1
  key d; sleep 2
  if A=$(rowdump R11A-NEW-DISCARD dc-armed "the pane after one D"); then
    STILL=$(exists doomed.txt); NAMED=$(cnt "$A" 'DELETES')
    key d; sleep 5
    key esc; sleep 2
    GONE=$([ "$(exists doomed.txt)" = 0 ] && echo 1 || echo 0)
    res R11A-NEW-DISCARD "one D arms a delete that names the file, the second deletes it" \
      $([ "$STILL" = 1 ] && [ "$NAMED" -ge 1 ] && [ "$GONE" = 1 ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
      "after one D the file is still on the server=$STILL and the footer named it x$NAMED; after the second D it is gone=$GONE; staging pane x$TITLE; dc-armed.xml"
  fi
else
  [ "$PANE" = 0 ] && resn R11A-NEW-DISCARD "the hunk pane for the file to discard" 0 "not reached: the panel route did not reach the file's row after the list was read twice - as the panel opened and again after its own Refresh row took a press ($PANEL_LIST_FILES; branch $PANEL_LIST_BRANCH) - so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

# ---- R11A-NEW-CTL: the control. A file whose only change is its mode has no line block at all, so the same Enter must
# ---- leave the index exactly as it was: nothing staged and the entry still 100644. A build that stages whatever is
# ---- under the view stages the mode change here, and this is the only row that would say so.
rmfile doomed.txt
sudo -u qa bash -c "printf '#!/bin/sh\necho one\n' > $REPO/mode.sh && chmod 644 $REPO/mode.sh && git -C $REPO add mode.sh && git -C $REPO commit -qm mode" || true
sudo -u qa chmod +x "$REPO/mode.sh"
openfile mode.sh
PANE=0; panel_pane mode.sh && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-NEW-CTL ct-pane "the hunk pane for the mode-only change"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key enter; sleep 4
  key esc; sleep 2
  N=$(cached_names | wc -l); M=$(mode_of mode.sh)
  res R11A-NEW-CTL "Enter on a change with no line blocks stages nothing and leaves the mode unstaged" \
    $([ "$N" -eq 0 ] && [ "$M" = 100644 ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
    "paths in the index after Enter: $N (must be 0); mode.sh's index entry: $M (must be 100644, the chmod is the unstaged change); staging pane x$TITLE; ct-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-NEW-CTL "the hunk pane for the mode-only change" 0 "not reached: the panel route did not reach the file's row after the list was read twice - as the panel opened and again after its own Refresh row took a press ($PANEL_LIST_FILES; branch $PANEL_LIST_BRANCH) - so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

kill $LCPID 2>/dev/null

MISSING=0
for r in $ALL_ROWS; do
  grep -q "| $r |" "$OUT/results.md" || { echo "| $r | declared, never written | SKIP | the run ended before this row; see the rows above it |" >> "$OUT/results.md"; MISSING=$((MISSING+1)); row_window_close; }
done
written=$(grep -cE '^\| [^|]+ \| [^|]* \| (PASS|FAIL|MANUAL|SKIP) \|' "$OUT/results.md" || true)
{ echo; echo "Declared rows: $(echo $ALL_ROWS | wc -w) ($(echo $ROWS | wc -w) feature, $(echo $PROBE_ROWS | wc -w) harness); written: $written; skipped: $MISSING; invalid: $(grep -c '| INVALID |' "$OUT/results.md" || true)"; } >> "$OUT/results.md"
if grep -q '| INVALID |' "$OUT/results.md"; then
  { echo; echo "INVALID rows - the screen was never obtained, so these rows measured nothing (not a product failure):"
    grep '| INVALID |' "$OUT/results.md" | sed -E 's/^\| ([^ ]+) \|.*\| INVALID \| (.*) \|$/  \1 - \2/'; } >> "$OUT/results.md"
fi
cat "$OUT/results.md"

DUMPLOG=${DUMP_STATS:-$OUT/dump-stats.txt}
LAUNDER=0
if [ -s "$DUMPLOG" ]; then
  for r in $(grep 'outcome=FAIL' "$DUMPLOG" 2>/dev/null | sed 's/^row=\([^ ]*\).*/\1/' | sort -u); do
    if grep -qE "^\| $r \| .* \| (PASS|FAIL) \|" "$OUT/results.md"; then
      LAUNDER=$((LAUNDER+1))
      sed -i -E "s/^\| $r \| (.*) \| (PASS|FAIL) \| (.*) \|$/| $r | \1 | INVALID | a verdict was computed from a dump the helper could not certify; see dump-stats.txt |/" "$OUT/results.md"
    fi
  done
fi
if [ "$LAUNDER" -gt 0 ]; then
  { echo; echo "INVALID RUN: $LAUNDER row(s) carried a verdict computed from a dump the helper could not certify; they are rewritten INVALID above. $(dump_stats)"; } | tee -a "$OUT/results.md"
  exit 2
fi
BAD=$(grep -c '| FAIL |' "$OUT/results.md" || true)
EMPTY=$(grep -cE '\| SKIP \||\| MANUAL \| NO-SIGNAL:|\| INVALID \|' "$OUT/results.md" || true)
echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY"
[ "$BAD" = 0 ] || exit 1
[ "$EMPTY" = 0 ] || exit 2
