#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort: a file put in the project folder while it is open appears in the tree. Usage: files_tree_arrives_rows.sh app-debug.apk outdir
#
# A DRAFT FOR QA TO ADOPT. QA owns the id, the four sentences and the matrix cell; this file is the mechanism. The id is
# read from the environment so QA can name it without editing the script:
ROW_ID=${ROW_ID:-FILES-TREE-ARRIVES}
#
# WHAT IT MEASURES, AND WHY IT IS A 2x2 RATHER THAN A ROW WITH A CONTROL
#   Two independent questions about the same file, asked in the same run: does the TREE list it, and does the PALETTE
#   find it. Four states, four sentences, because a row that returns one verdict for four different states is the shape
#   this tree spent a day removing.
#
#     tree yes, palette yes -> PASS
#     tree no,  palette yes -> FAIL: the tree builds its list when the project opens and does not notice files that
#                              arrive afterwards. The restart separates "does not notice" from "never carries it".
#     tree no,  palette no  -> FAIL, its own sentence: the app cannot find a file that is on disk. Worse than staleness,
#                              and not an abstention.
#     tree yes, palette no  -> FAIL, a third sentence: the tree shows it and the search does not - a search defect.
#
#   THE PALETTE IS AN OBSERVATION, NOT A GUARANTEED CONTROL, which is why it cannot stop the verdict on its own. On the
#   build QA holds it answers index=0 of 0 for a file that is on disk, so a control that fails would take the row quiet
#   exactly when the app is worst. `ls` is what decides the precondition, and the app is what is being measured.
#
# THE ANCHOR IS THE ROW'S OWN, PUSHED BEFORE THE PROJECT OPENS. The restart brings the app up; it does not guarantee the
# project. So anchor.txt goes to the folder first, the tree is proved to be that folder's tree by carrying it, and after a
# restart the same proof is made again. A fixture the row pushes for the anchor is what makes the proof non-circular: it
# was on disk before the list was built, so its presence cannot be explained by the arrival being measured.
#
# NO 2>/dev/null ON ANY READ, and every failed read is a NO-SIGNAL that names itself. The tree check never taps: tree_pick
# finds AND taps, and a tap opens the file and changes the screen being measured. The tree is read with dump/texts after
# scrolling it to its end.
#
# THE RESTART COPIES tree_rows.sh:217 (force-stop then start), NOT :94, which clears the app's data and would take the
# project with it.

DIR=/sdcard/Documents/kpproj
# THE TWO NAMES SORT BEFORE EVERY OTHER FIXTURE IN THIS FOLDER, AND THAT IS THE SCOPING. The row reads the tree at its
# HEAD - no End, no scroll - because a list that renders lazily is only read where it is drawn, and the folder is shared
# with fifty other row scripts that leave their fixtures in it. A name that sorts first cannot be pushed off the head by
# their files, so the absence of this one at the head is a reading about the app rather than about the population. '0-'
# is before every letter and every higher digit, and 0-anchor before 0-arrived, so the anchor proves the head is on
# screen in the same dump the arrival is looked for in.
ANCHOR=0-anchor.txt
ARRIVED=0-arrived.txt

# --- the four sentences, at file scope so the self-test can drive them ----------------------------------------------
# verdict_for TREE(1/0) PALETTE(1/0) -> a key naming which sentence applies. The sentences themselves are written where
# they are emitted, with the population interpolated, because a sentence here could not carry the counts.
verdict_for() { # tree(1/0) palette(1/0) -> pass|stale|blind|search
  case "$1$2" in
    11) echo pass ;;
    01) echo stale ;;
    00) echo blind ;;
    10) echo search ;;
    *)  echo bad-input ;;
  esac
}
expect() { # label want got
  if [ "$2" = "$3" ]; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s (want %s got %s)\n' "$1" "$2" "$3"; SELF_TEST_FAILED=$((SELF_TEST_FAILED+1)); fi
}
SELF_TEST_FAILED=0

if [ "${1:-}" = "--self-test" ]; then
  # FOUR STATES, FOUR ANSWERS. The classifier is the part that can be wrong; asserting that a boolean is true is not.
  expect 'tree yes, palette yes: pass'                       pass   "$(verdict_for 1 1)"
  expect 'tree no,  palette yes: staleness, not blindness'   stale  "$(verdict_for 0 1)"
  expect 'tree no,  palette no:  the app cannot find it'     blind  "$(verdict_for 0 0)"
  expect 'tree yes, palette no:  a search defect'            search "$(verdict_for 1 0)"
  expect 'anything else is not a verdict'                    bad-input "$(verdict_for x 1)"
  exit "$SELF_TEST_FAILED"
fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # the ledger names the build it measured (report 2026-12-26-0a6c20b0)
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs_reader.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/unrun_rows.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> the file in the tree
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"   # texts(), status(), tapt(): the readers the libs below call
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"      # crashed(): row_cells' guard asks whether the app died
# SOURCING IS NOT SETUP: anr.inc.sh defines anr_suppress(), which dismisses the ANR dialog that would otherwise sit over
# the tree this row reads, and this file never called it. It runs once, after the device is up and before the project is
# opened, so a dialog left by the previous leg cannot be mistaken for a tree that does not carry the file.
anr_suppress
# alive() IS THE DRIVER'S OWN, because it needs $PKG and every driver that uses the row guard defines it. A library that
# calls it without defining it is the silent failure lib/openfile.inc.sh's header describes: command not found at the
# first call, the guard's own read returns nothing, and the cell abstains two steps later in the product's language.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }

# THE TREE, READ WITHOUT TAPPING. Focus the tree, scroll it to its end, then dump. A file in a list that renders lazily is
# only in the dump when it is on screen, so the scroll is part of the read rather than a courtesy.
tree_lists() { # name -> 0 when the name is in the tree's dump, 1 when it is not, 2 when the tree could not be read
  cshift e; sleep 1
  key end; sleep 1
  local i
  for i in 1 2 3; do
    if ! dump "tree-arr$i" >/dev/null; then TREE_WHY="$(dump_reason)"; return 2; fi
    if grep -qF "text=\"$1\"" "$OUT/tree-arr$i.xml"; then return 0; fi
    adb shell input swipe 300 1200 300 400; sleep 1
  done
  return 1
}
# HOW MANY NODES THE TREE CARRIES, for the population line. Counts the dump's text attributes that look like file rows:
# a name with a dot in it, which is what the fixture files are. Stated as what it counts rather than as "files", because a
# dump cannot tell a file row from a folder row with a dot in its name.
# THE HEAD OF THE LIST, READ WHERE IT IS DRAWN. cshift e focuses the tree and nothing scrolls it: the dump is the list as
# the app opened it, which is the head. Returns 0 when the name is in that dump, 1 when it is not, 2 when the dump could
# not be read - the same three answers tree_lists gives, so a caller can treat a failed read differently from an absence.
tree_lists_top() { # name -> 0 found, 1 absent, 2 unreadable
  cshift e; sleep 1
  if ! dump "tree-top" >/dev/null; then TREE_WHY="$(dump_reason)"; return 2; fi
  grep -qF "text=\"$1\"" "$OUT/tree-top.xml" && return 0
  return 1
}
tree_rows_seen() { # dump-name -> the count on stdout, 1 when the dump could not be read
  dump "$1" >/dev/null || return 1
  grep -o 'text="[^"]*\.[a-z0-9]\{1,5\}"' "$OUT/$1.xml" | sort -u | wc -l | tr -d ' '
}
ls_count() { adb shell "ls $DIR" | grep -c . ; }

# --- the fixture the row owns, and the project it opens ------------------------------------------------------------
adb shell mkdir -p "$DIR"
printf 'anchor\n' > "$OUT/$ANCHOR"
adb push "$OUT/$ANCHOR" "$DIR/$ANCHOR" >/dev/null
ON_DISK_BEFORE=$(ls_count)
case "$(adb shell "ls $DIR")" in
  *"$ANCHOR"*) : ;;
  *) echo "FATAL: $ANCHOR did not reach $DIR, so the tree could never be proved to be that folder's tree" >&2; exit 2 ;;
esac

if ! openfile "^$ANCHOR\$" kpproj; then
  resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "the project could not be opened on $ANCHOR: $OPENFILE_WHY. Not a product finding"
  unrun_rows_flush; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0
fi
TREE_ANCHOR=0; HEAD_OK=0
tree_lists_top "$ANCHOR"; case $? in 0) TREE_ANCHOR=1; HEAD_OK=1 ;; esac
if [ "$TREE_ANCHOR" != 1 ]; then tree_lists "$ANCHOR"; case $? in 0) TREE_ANCHOR=1 ;; esac; fi
if [ "$TREE_ANCHOR" != 1 ]; then
  resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "the tree does not carry $ANCHOR, which was on disk before the project was opened (${TREE_WHY:-no tree dump matched}), so the tree is not proved to be $DIR's tree and nothing below would be measuring the project. Not a product finding"
  unrun_rows_flush; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0
fi
TREE_BEFORE=$(tree_rows_seen tree-arr3) || TREE_BEFORE=""

# --- the arrival --------------------------------------------------------------------------------------------------
printf 'arrived %s\n' "$(date +%s)" > "$OUT/$ARRIVED"
adb push "$OUT/$ARRIVED" "$DIR/$ARRIVED" >/dev/null
LS_OUT=$(adb shell "ls $DIR")
ON_DISK=$(printf '%s\n' "$LS_OUT" | grep -c .)
case "$LS_OUT" in
  *"$ARRIVED"*) : ;;
  *) resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "$ARRIVED is not on disk after the push (ls $DIR does not name it), so nothing arrived and the rows below would measure an absence the row created. Not a product finding"
     unrun_rows_flush; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0 ;;
esac

# --- the two questions, asked independently ------------------------------------------------------------------------
TREE_OK=0; TREE_WHY=""
tree_lists_top "$ARRIVED"
case $? in
  0) TREE_OK=1; HEAD_OK=1 ;;
  2) TREE_WHY="the tree could not be read: $TREE_WHY" ;;
esac
if [ "$TREE_OK" != 1 ]; then
  tree_lists "$ARRIVED"
  case $? in
    0) TREE_OK=1 ;;
    2) TREE_WHY="the tree could not be read: $TREE_WHY" ;;
  esac
fi
# NO NAME AT THE HEAD IS ONLY A FINDING IF THE HEAD WAS READ. The arrival sorts first, so the head dump is where it has to
# be; when that dump did not carry the anchor either, the head was never on screen and the absence is this read's, not the
# app's - NO-SIGNAL with the population beside it, never the FAIL the scroll-limited read used to produce on a folder
# another row had filled.
if [ "$TREE_OK" != 1 ] && [ "$HEAD_OK" != 1 ]; then
  resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "the head of the list was never on screen: the dump taken without scrolling carried neither $ANCHOR nor $ARRIVED (${TREE_WHY:-no dump matched}), so a list that does not show $ARRIVED at its head is a list this read did not reach rather than a tree that lost the file. Not a product finding; the folder held $(ls_count) file(s) on disk"
  unrun_rows_flush; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0
fi
TREE_AFTER=$(tree_rows_seen tree-arr3) || TREE_AFTER=""
shot tree-arrives

# THE PALETTE, as an observation: the app's own commit line says which row it took, or that it took none.
MARK=$(wc -l < "$OUT/logcat-full.txt")
cshift p; sleep 1; txt "$ARRIVED"; sleep 1
shot palette-arrives
PAL_LINE=$(tail -n +$((MARK + 1)) "$OUT/logcat-full.txt" | grep -o 'palette enter mode=FILES[^"]*committed=[a-z]*' | tail -1)
key esc; sleep 1
PAL_OK=0
case "$PAL_LINE" in
  *"committed=row"*) PAL_OK=1 ;;
  "") PAL_WHY="the palette wrote no 'palette enter mode=FILES ... committed=' line after the query" ;;
esac

STATE=$(verdict_for "$TREE_OK" "$PAL_OK")
RESTARTED=no; RESTART_NOTE=""
if [ "$TREE_OK" != 1 ]; then
  # THE RESTART IS FOUR STEPS, AND THE THIRD IS THE ONE THAT MATTERS: the app comes back, but the PROJECT may not. So the
  # project is re-opened the way it was opened the first time, and the tree is proved to be $DIR's tree by carrying the
  # anchor before the arrival is looked for again. A tree that cannot be proved is NO-SIGNAL, not FAIL.
  RESTARTED=yes
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/.MainActivity" >/dev/null; sleep 6
  if ! openfile "^$ANCHOR\$" kpproj; then
    resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "after a restart the project could not be re-opened on $ANCHOR ($OPENFILE_WHY), so the second look would have been at a tree that was never the project's. Not a product finding. The first look: ${TREE_WHY:-the tree did not list $ARRIVED}"
    unrun_rows_flush; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0
  fi
  TREE_ANCHOR2=0
  tree_lists "$ANCHOR"; case $? in 0) TREE_ANCHOR2=1 ;; esac
  if [ "$TREE_ANCHOR2" != 1 ]; then
    resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "after the restart the tree does not carry $ANCHOR (${TREE_WHY:-no dump matched}), so it is not proved to be $DIR's tree and the second look is not a measurement. Not a product finding"
    unrun_rows_flush; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 0
  fi
  TREE_OK2=0
  tree_lists "$ARRIVED"; case $? in 0) TREE_OK2=1 ;; esac
  shot tree-after-restart
  if [ "$TREE_OK2" = 1 ]; then
    RESTART_NOTE="it appears after a restart, so the list is built when the project opens"
    TREE_OK=1
  else
    RESTART_NOTE="it does not appear even on a fresh list, so this is not a delayed refresh"
  fi
fi

POP="the folder held $ON_DISK file(s) on disk (from ls) and the tree listed ${TREE_AFTER:-an unreadable count} dotted name(s); the file added was $ARRIVED; a restart happened: $RESTARTED${RESTART_NOTE:+ ($RESTART_NOTE)}"
case "$STATE" in
  pass)
    res "$ROW_ID" "a file put in the project folder while it is open appears in the tree: $ARRIVED is listed after it was pushed to an open project, and the palette finds it in the same run" 1 "see tree-arrives.png palette-arrives.png; palette line: ${PAL_LINE:-none}; $POP" ;;
  stale)
    res "$ROW_ID" "a file put in the project folder while it is open appears in the tree: the palette found it and the tree did not, so the tree builds its list when the project opens and does not notice files that arrive afterwards${RESTART_NOTE:+ - and $RESTART_NOTE}" 0 "see tree-arrives.png tree-after-restart.png; palette line: ${PAL_LINE:-none}; ${TREE_WHY:-the tree dump carried no $ARRIVED}; $POP" ;;
  blind)
    res "$ROW_ID" "a file put in the project folder while it is open appears in the tree: neither the tree nor the palette carries $ARRIVED although ls names it on disk - the app cannot find a file that is there, which is worse than a stale list" 0 "see tree-arrives.png palette-arrives.png; palette line: ${PAL_LINE:-none}; ${PAL_WHY:-}${TREE_WHY:-}; $POP" ;;
  search)
    res "$ROW_ID" "a file put in the project folder while it is open appears in the tree: the tree lists $ARRIVED and the palette does not find it, which is a search defect rather than a tree one" 0 "see tree-arrives.png palette-arrives.png; palette line: ${PAL_LINE:-none}; ${PAL_WHY:-}; $POP" ;;
  *)
    resn "$ROW_ID" "a file put in the project folder while it is open appears in the tree" "the two readings did not classify: tree=$TREE_OK palette=$PAL_OK. Not a product finding" ;;
esac

unrun_rows_flush
kill "$LCPID" 2>/dev/null || true
cat "$OUT/results.md"
. "$(dirname "$0")/lib/row_evidence.inc.sh"
. "$(dirname "$0")/lib/exit_tail.inc.sh"
