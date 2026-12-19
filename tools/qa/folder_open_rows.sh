#!/usr/bin/env bash
# KeyPort folder-open rows (the SAF tree picker). Usage: folder_open_rows.sh app-debug.apk outdir
#
# WHY THIS IS ITS OWN SCRIPT. "File: Open Folder" (Ctrl+Shift+O) is the app's only way to give it a project, and nothing
# measured it. The subfolder scripts reach the picker as SETUP - subfolder_restart_dirty.sh opens a root and then
# measures the switch - so a build whose picker result was dropped, whose root was set to the parent, or whose tree
# listed nothing would still have gone green in every row that exists. A producer for this path has to stay small: one
# command, one picker pass, two assertions, and a control that proves the reader can fail. run_f01_f22.sh is the wrong
# place for it for the reason caret_rows.sh's header gives - an arm in there costs a full run, and this costs minutes.
#
# WHAT IT MEASURES, AND WHAT TURNS IT RED. tools/qa/mutations/folder-open-noop.patch makes openFolder() return before
# it builds the workspace, so the picker finishes and nothing becomes the project: FO-OPEN and FO-FILE go red on it and
# FO-OPEN-CTL still passes, because the control judges the reader and not the product.
#   FO-OPEN  the app's own command opens the system tree picker, and the folder chosen there becomes the project: the
#            sidebar names it and the tree lists the folder's two files and NOT the file that sits beside it in the
#            parent, which is what separates "the root is the folder I picked" from "the root is Downloads".
#   FO-FILE  the tree row for a.py opens that file in the editor with its own bytes, so the granted tree is readable and
#            not merely listed.
#   FO-OPEN-CTL  the tree reader reads a row's own text: the folder's dump says yes, the parent's dump says no, and a
#            dump where the name is only part of a longer string says no.
#
# A PICKER THAT DOES NOT COME UP IS NOT A PRODUCT FINDING. Every step of the picker pass either lands or sets PICK_WHY
# naming what the screen said, and both measured rows then write NO-SIGNAL with that reason - the same rule the rest of
# this tree follows: a row that never reached its subject has not judged the build.
#
# NO ROW HERE JUDGES A FAIL. The verdict of the run is the ledger's and control_assert.py's; lib/exit_tail.inc.sh ends
# the run on what it measured, so a mutation leg can ask these rows to go red without the script killing its own job.
APK=$1; OUT=${2:-folder-open-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
FOLDER=kp_saf_split           # the folder the picker is sent to, and the name the sidebar has to carry
PARENT_ONLY=kp_saf_parent.py  # a file in Downloads beside the folder, never inside it
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/anr.inc.sh"          # anr_suppress: the ANR dialog would cover the screen a row reads
. "$(dirname "$0")/lib/storage.inc.sh"      # storage_grant: pm clear takes the all-files grant with it
. "$(dirname "$0")/lib/env_precondition.inc.sh"   # env_precondition: a leg that cannot reach the device measured the host
. "$(dirname "$0")/lib/row_cells.inc.sh"    # res(): the asserting emitter, with the device guard and the evidence check
. "$(dirname "$0")/lib/rows.inc.sh"         # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/dump.inc.sh"         # dump(): the screen, with the retries a first-frame dump needs
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one node reader: text vs content-desc, and a node whose text holds a '>'
. "$(dirname "$0")/lib/ready.inc.sh"        # dismiss_welcome(): the Welcome page would sit over the tree
anr_suppress "$OUT" setup || true
# PROVENANCE BEFORE THE HEADER, so the line it stamps lands inside the table rather than above it.
stamp_provenance
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# ROWLOG IS NOT THIS DRIVER'S TO SET, AND IT IS A LINE NUMBER RATHER THAN A FILE. lib/row_window.inc.sh (sourced by
# lib/row_cells.inc.sh) defines it as the log's length when the previous row ended and moves it from the emitter itself.
# This line used to hand it the log's PATH, so every row's crash check answered "the window 'fo-out/logcat-full.txt' is
# not a line number" and crashed() never read a line - a guard that reported on nothing, in the one row that is meant to
# notice an ANR (run 50475644629, FO-OPEN). Nothing here assigns it.
env_precondition kvm adb || { kill $LCPID 2>/dev/null; exit 2; }

# WHAT THE INCLUDES ABOVE ASK OF THIS DRIVER, and they ask it whether or not a row here calls it: lib/ready.inc.sh's
# edready() presses Ctrl+A and types, lib/row_cells.inc.sh's guard calls alive(), and both are in this driver's closure
# the moment the libs are sourced. lib_closure_check reds a driver whose closure calls a function nothing defines, so
# these three are defined here rather than the libs being dropped for the one helper this script uses from them
# (dismiss_welcome). The key map carries the one combination the includes name; a table of thirty keys this script never
# presses would be capability that measures nothing.
CTRL=113; SHIFT=59
declare -A K=([a]=29)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]:-$1}; sleep 1; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
alive() { $ADB shell pidof $PKG >/dev/null || { sleep 2; $ADB shell pidof $PKG >/dev/null; }; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
texts() { dump "$1" >/dev/null; grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -v '^$'; }
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# THE TAP READER IS THE LIBRARY'S, NOT A COPY. A driver's own copy parsed nodes with a pattern that stops at the first
# '>', so a picker row or a tree row whose label carries one parses as if it carried nothing: the tap never happens and
# the row reports on a screen it never touched. text_attrs_tap compares the label unescaped, the way the screen shows it.
tapt() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }

# THE TREE READER, AND THE ONLY THING THAT DECIDES WHETHER A FILE IS IN THE TREE. It reads a node whose TEXT is exactly
# the name: the app renders a tree row as Text(row.name) (MainActivity.kt:1621), and a name that appears inside a longer
# string - a path in the status bar, a toast, the folder's own label - is not a row. FO-OPEN-CTL is what proves that.
# THE LINES COME FROM lib/text_attrs.inc.sh IN TEXT MODE, so the dump is parsed by the library's quote-aware reader and a
# row that publishes its name only in content-desc is not read as a tree row - which is the claim this reader makes.
tree_has_file() { # xml-path  name -> 1 when a node's own text is exactly name
  local side="$OUT/tree-$(basename "$1" .xml).textsrc.txt"
  text_attrs_read "$1" "$side" text 2>/dev/null | grep -Fxq -- "$2" && echo 1 || echo 0
}
tree_has() { # dump-name  name
  tree_has_file "$OUT/$1.xml" "$2"
}
sidebar_has() { # dump-name -> 1 when the sidebar's folder label is the fixture folder (MainActivity.kt:1807 renders ws.name)
  # IT READS THE DUMP THE CALLER TOOK, and does not take a second one: two dumps of one screen are two chances to read a
  # different screen, and the row's evidence cell names the file this reads. The label is matched whole, because a
  # substring match would accept a status line or a toast that merely mentions the folder.
  local side="$OUT/$1.sidebar.textsrc.txt"
  text_attrs_read "$OUT/$1.xml" "$side" text 2>/dev/null | grep -qE "^$(printf '%s' "$FOLDER" | sed 's/[.[\*^$]/\\&/g')(  ◀)?$" && echo 1 || echo 0
}

app_start() { # a cold app with no remembered root: pm clear takes the grant and the tree pref with it
  $ADB shell am force-stop $PKG >/dev/null 2>&1
  $ADB shell pm clear $PKG >/dev/null 2>&1; sleep 2
  storage_grant >/dev/null 2>&1 || true
  $ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 8
  dump boot >/dev/null; dismiss_welcome boot >/dev/null 2>&1 || true
  sleep 1
}

# THE PICKER PASS. Each step either lands or leaves PICK_WHY naming the screen it saw, so the two measured rows write
# NO-SIGNAL with that reason instead of redding a build the harness never reached. The taps are by text, not by
# coordinates: the picker's layout is the system's and it changes between images.
saf_pick_folder() { # -> 0 when the picker finished on $FOLDER, 1 with PICK_WHY
  PICK_WHY=
  $ADB shell input keycombination $CTRL $SHIFT 43 >/dev/null; sleep 3   # Ctrl+Shift+O = "File: Open Folder" (MainActivity.kt:347)
  local i
  for i in $(seq 1 25); do
    dump picker-open >/dev/null
    xml_has picker-open 'package="com.google.android.documentsui"' && break
    sleep 1
  done
  if ! xml_has picker-open 'package="com.google.android.documentsui"'; then
    PICK_WHY="the folder picker did not come up: picker-open.xml is not package=\"com.google.android.documentsui\" after 25s, so the chord opened nothing"
    return 1
  fi
  # Downloads is where the fixture is. The drawer may already show it as a root; if it does not, open the roots list and
  # take it from there. Either way the next dump has to carry the folder row itself.
  if ! tree_has picker-open "$FOLDER"; then
    tapt picker-roots '^Show roots$|Navigate up' || true
    tapt picker-roots '^Downloads$' || true
    sleep 2; dump picker-downloads >/dev/null
  else
    cp "$OUT/picker-open.xml" "$OUT/picker-downloads.xml"
  fi
  if ! tree_has picker-downloads "$FOLDER"; then
    PICK_WHY="the picker never showed a row named $FOLDER (picker-downloads.xml; the roots list carries: $(texts picker-downloads | tr '\n' '|' | cut -c1-200))"
    return 1
  fi
  # THE ROW TAP IS RETRIED ON A FRESH DUMP, AND ITS FAILURE SAYS WHAT THE DUMP CARRIED. On run 50475644629 the row was
  # on the screen - tree_has read a node whose own text is exactly $FOLDER - and text_attrs_tap still answered nothing, so
  # the row said "could not be tapped" and no reader could tell a picker list that has not been laid out yet (no bounds on
  # the label node, which is what the library's tap needs) from a label this reader cannot address at all. Three dumps,
  # then the reason counts what is actually in the file: the nodes carrying the label, and every node against every box.
  local try
  TAP_TRY=
  TAP_NOTE=
  for try in 1 2 3; do
    if tapt picker-downloads "^$(printf '%s' "$FOLDER" | sed 's/[.[\*^$]/\\&/g')$"; then
      TAP_TRY=$try
      [ "$try" -gt 1 ] && TAP_NOTE="; the folder row was tapped on attempt $try of 3"
      break
    fi
    sleep 2; dump picker-downloads >/dev/null
  done
  if [ -z "$TAP_TRY" ]; then
    local lbl nodes boxes verdict
    lbl=$(text_attrs_read "$OUT/picker-downloads.xml" "$OUT/picker-downloads.textsrc.txt" text 2>/dev/null | grep -Fxc -- "$FOLDER")
    nodes=$(grep -o '<node' "$OUT/picker-downloads.xml" 2>/dev/null | wc -l)
    boxes=$(grep -o 'bounds="' "$OUT/picker-downloads.xml" 2>/dev/null | wc -l)
    if [ "$nodes" != "$boxes" ]; then
      verdict="so the dump itself is incomplete: $((nodes - boxes)) node(s) carry no box and a tap needs one"
    else
      verdict="so every node in the dump carries a box and none of them carries the label as text or content-desc, which is a reader that cannot address this picker rather than a picker that did not show the folder"
    fi
    PICK_WHY="the picker showed a $FOLDER row but it could not be tapped on 3 fresh dumps (picker-downloads.xml): $lbl node(s) carry that exact text, the dump holds $nodes <node> tag(s) against $boxes bounds box(es), $verdict"
    return 1
  fi
  sleep 2; dump picker-inside >/dev/null
  # USE THIS FOLDER is the picker's confirmation; it is disabled until a folder is chosen, so its state is the check that
  # the tap above selected something.
  if ! grep -q 'text="USE THIS FOLDER"' "$OUT/picker-inside.xml" 2>/dev/null; then
    PICK_WHY="the picker did not offer USE THIS FOLDER after the $FOLDER row was tapped (picker-inside.xml)"
    return 1
  fi
  tapt picker-inside '^USE THIS FOLDER$' || { PICK_WHY="USE THIS FOLDER was on screen but could not be tapped (picker-inside.xml)"; return 1; }
  sleep 2; dump picker-confirm >/dev/null
  # The grant dialog is the system's second step on some images and absent on others: tap it when it is there, and do not
  # require it, because requiring a step that a newer image drops is how a row goes red on a working build.
  if grep -qE 'text="(ALLOW|Allow)"' "$OUT/picker-confirm.xml" 2>/dev/null; then
    tapt picker-confirm '^(ALLOW|Allow)$' || true; sleep 2
  fi
  dump picker-done >/dev/null
  if xml_has picker-done 'package="com.google.android.documentsui"'; then
    PICK_WHY="the picker still holds the screen after USE THIS FOLDER (picker-done.xml), so the result was never delivered to the app"
    return 1
  fi
  return 0
}

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
# THE FIXTURE IS BUILT ON THE DEVICE AND READ BACK. A push that landed nothing would make every row below a statement
# about an empty folder, so the folder's own listing is the precondition and the file beside it is the parent marker.
$ADB shell rm -rf "/sdcard/Download/$FOLDER" >/dev/null 2>&1
$ADB shell mkdir -p "/sdcard/Download/$FOLDER" >/dev/null 2>&1
printf 'value = 1\n' > "$OUT/a.py"; printf 'value = 2\n' > "$OUT/b.py"; printf 'parent = 1\n' > "$OUT/$PARENT_ONLY"
$ADB push "$OUT/a.py" "/sdcard/Download/$FOLDER/a.py" >/dev/null 2>&1
$ADB push "$OUT/b.py" "/sdcard/Download/$FOLDER/b.py" >/dev/null 2>&1
$ADB push "$OUT/$PARENT_ONLY" "/sdcard/Download/$PARENT_ONLY" >/dev/null 2>&1
FIXLIST=$($ADB shell ls "/sdcard/Download/$FOLDER" 2>/dev/null | tr -d '\r' | tr '\n' ' ')
case "$FIXLIST" in *a.py*b.py*) : ;; *) echo "| FIXTURE | the fixture folder carries a.py and b.py | NO-SIGNAL | the push did not land: ls /sdcard/Download/$FOLDER read '$FIXLIST' |" >> "$OUT/results.md"; kill $LCPID; exit 2 ;; esac

# ===== FO-OPEN and FO-FILE: ONE PICKER PASS, TWO ROWS. A second pass would double the cost and the risk of a picker
# that does not come up, and the second row reads the screen the first one left: the tree it just opened. =====
# THE PARENT MARKER IS THE POINT of FO-OPEN. Downloads holds the file beside the folder; a tree that lists it is rooted
# at Downloads, which is what a dropped or misdelivered picker result looks like from the screen.
app_start
if saf_pick_folder; then
  sleep 3; dump fo-open >/dev/null; shot fo-open
  SIDE=$(sidebar_has fo-open)
  A=$(tree_has fo-open a.py); B=$(tree_has fo-open b.py); P=$(tree_has fo-open "$PARENT_ONLY")
  res FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project (sidebar '${FOLDER}': $SIDE; tree rows a.py: $A, b.py: $B; the parent's own $PARENT_ONLY in the tree: $P$TAP_NOTE)" \
    $([ "$SIDE" = 1 ] && [ "$A" = 1 ] && [ "$B" = 1 ] && [ "$P" = 0 ] && echo 1 || echo 0) \
    "picker-open.xml picker-downloads.xml picker-inside.xml picker-done.xml fo-open.xml fo-open.png"
  # FO-FILE IS A VERDICT ONCE THE PICKER HAS FINISHED. The folder was chosen and the app came back to its own screen, so
  # a tree with no a.py row in it is the product not listing the folder it was given - not a harness gap. That is the
  # difference between this branch and the NO-SIGNAL below it, where the picker never reached a folder at all.
  if tapt fo-open '^a.py$'; then
    sleep 3; dump fo-file >/dev/null; shot fo-file
    C=$(texts fo-file | grep -c '^value = 1$'); ST=$(status fo-file)
    res FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes ('value = 1' node: $C; status '${ST:-none}')" \
      $([ "$C" -ge 1 ] && echo 1 || echo 0) "fo-file.xml fo-file.png"
  else
    res FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 \
      "no tree row named a.py could be tapped after the picker finished on $FOLDER (fo-open.xml): the tree the app shows after a folder is chosen carries no row for the file that is in it, so there was nothing to open"
  fi
else
  resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project" "$PICK_WHY"
  resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" "not run: $PICK_WHY"
fi

# ===== FO-OPEN-CTL: the reader that decides both rows above, judged on three literal screens. =====
# A control that only ever sees the real dump proves nothing: these three worlds are the folder (yes), the parent (no),
# and a screen where the name is only part of a longer string (no) - which is the shape that would let a stale label
# stand in for a tree row.
# THE THREE SCREENS GO THROUGH THE SAME READER THE ROWS USE, from files, so the control exercises the reader rather than
# a second copy of it.
printf '%s' '<node text="a.py" bounds="[0,0][10,10]"/><node text="b.py" bounds="[0,0][10,10]"/>' > "$OUT/ctl-folder.xml"
printf '%s' "<node text=\"$PARENT_ONLY\" bounds=\"[0,0][10,10]\"/><node text=\"$FOLDER\" bounds=\"[0,0][10,10]\"/>" > "$OUT/ctl-parent.xml"
printf '%s' "<node text=\"$FOLDER/a.py (unsaved)\" bounds=\"[0,0][10,10]\"/>" > "$OUT/ctl-substr.xml"
CTL_OK=$([ "$(tree_has_file "$OUT/ctl-folder.xml" a.py)" = 1 ] && [ "$(tree_has_file "$OUT/ctl-parent.xml" a.py)" = 0 ] && [ "$(tree_has_file "$OUT/ctl-substr.xml" a.py)" = 0 ] && echo 1 || echo 0)
res FO-OPEN-CTL "the tree reader reads a row's own text: the folder's screen says yes, the parent's says no, and a longer string that carries the name says no" $CTL_OK \
  "three literal screens read by lib/text_attrs.inc.sh, the same reader the two rows above use: ctl-folder.xml -> 1, ctl-parent.xml -> 0, ctl-substr.xml -> 0"

kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
. "$(dirname "$0")/lib/exit_tail.inc.sh"
