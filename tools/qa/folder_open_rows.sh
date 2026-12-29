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
#   FO-OPEN  the app's own command opens the system tree picker, and the folder chosen there becomes the project: the app
#            writes its own "welcome.close reason=tree" line, the sidebar names it and the tree lists the folder's two
#            files and NOT the file that sits beside it in the parent, which is what separates "the root is the folder I
#            picked" from "the root is Downloads". The log line is the positive half and the dumps are the rest: a
#            screen can carry a sidebar and rows for the wrong reason, and only the app's own line says it received the
#            tree the picker returned. The row
#            starts on the cold-start Welcome page and requires that page to be GONE after the open, so it measures the
#            open taking the page down rather than a screen the harness cleared first; a page still up afterwards is a
#            FAIL, and a first screen that never carried the page is NO-SIGNAL.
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
. "$(dirname "$0")/lib/screen.inc.sh"   # tapt_effect(): the tap, and the screen read that proves it landed
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK this leg was invoked with, refusing a flag there
APK=$(apk_arg "$@") || exit 2; OUT=${2:-folder-open-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
FOLDER=kp_saf_split           # the folder the picker is sent to, and the name the sidebar has to carry
# THE FIXTURE LIVES IN DCIM, AND THE REASON IS THE OS. Android 11+ refuses Download, Documents and the root of internal
# storage as a tree: the picker draws "Can't use this folder / To protect your privacy, choose another folder" where the
# contents would have been, and never lists them. On 2026-12-28 the leg read that screen three times, called it "a
# Downloads listing without the folder", and the diagnosis spent twenty minutes in MediaStore for a folder the OS had
# refused to show. DCIM is grantable and ExternalStorageProvider reads the filesystem directly, so no media rescan is
# needed and `cmd media` (absent on this image anyway) is not used.
FIXTURE_DIR=/sdcard/DCIM
PARENT_ONLY=kp_saf_parent.py  # a file in DCIM beside the folder, never inside it
mkdir -p "$OUT"; : > "$OUT/results.md"
UNRUN_WHY="the script exited before this row ran"
# EVERY DECLARED ID GETS A ROW, EVEN WHEN THE SCRIPT STOPS: run 51894428011 counted 13 declared ids this script never
# wrote, because the picker setup returns before them. The flush reads the declarations from this file.
. "$(dirname "$0")/lib/unrun_rows.inc.sh"   # unrun_rows_flush(): every declared id the ledger is missing, when the script stops
trap 'unrun_rows_on_exit "$?" "row_evidence_sweep"' EXIT
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_read_back(): the grant is the path the app logged, not the tap that was sent
. "$(dirname "$0")/lib/saf_picker_state.inc.sh"   # picker_state(): the picker's screen is a refusal, a listing, or unreadable - three facts
. "$(dirname "$0")/lib/grant_stop.inc.sh"   # grant_stop(): the run that never got its grant, counted and answered 2
. "$(dirname "$0")/lib/anr.inc.sh"          # anr_suppress: the ANR dialog would cover the screen a row reads
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
. "$(dirname "$0")/lib/storage.inc.sh"      # storage_grant: pm clear takes the all-files grant with it
. "$(dirname "$0")/lib/env_precondition.inc.sh"   # env_precondition: a leg that cannot reach the device measured the host
. "$(dirname "$0")/lib/row_cells.inc.sh"    # res(): the asserting emitter, with the device guard and the evidence check
. "$(dirname "$0")/lib/rows.inc.sh"         # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/logcount.inc.sh"   # count_read()/count_occurrences(): a count that can say the read failed
. "$(dirname "$0")/lib/safpick.inc.sh"     # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"     # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
. "$(dirname "$0")/lib/dump.inc.sh"         # dump(): the screen, with the retries a first-frame dump needs
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one node reader: text vs content-desc, and a node whose text holds a '>'
. "$(dirname "$0")/lib/panel_named.inc.sh"   # panel_named(): which section the app is on, read from the app's own window-focus line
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
# THE KEY MAP IS THE LIBRARY'S. This file carried its own copy, and a copy that large answers a name the library
# answers differently without anybody noticing until a row presses the wrong key - which is the drift
# keymap_defaults_check exists for. Sourced before the helpers below, which read ${K[...]}.
. "$(dirname "$0")/lib/keycodes.inc.sh"
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]:-$1}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]:-$1}; sleep 1; }
alive() { $ADB shell pidof $PKG >/dev/null || { sleep 2; $ADB shell pidof $PKG >/dev/null; }; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
# THE TEXT READER IS THE LIBRARY'S, AND IT DECODES THE WAY THE SCREEN READS. This used to grep text="..." out of the dump
# and strip the prefix, which leaves an XML-escaped newline in the value: the editor publishes its first line as
# text="value = 1&#10;", so a row asserting `^value = 1$` counted 0 on a file that had opened with its own bytes (FO-FILE,
# run on b477395d - plain `grep -c "value = 1"` on the same dump returns 1). An escaped newline is a multi-line value, so
# the reader that already unescapes every attribute is the one that should answer, and every row keeps a plain assertion.
texts() { dump "$1" >/dev/null; text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" "${2:-text}"; }
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# THE TAP READER IS THE LIBRARY'S, NOT A COPY. A driver's own copy parsed nodes with a pattern that stops at the first
# '>', so a picker row or a tree row whose label carries one parses as if it carried nothing: the tap never happens and
# the row reports on a screen it never touched. text_attrs_tap compares the label unescaped, the way the screen shows it.
tapt() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
# TREE_PICK'S CONTRACT IS tap_text, AND THIS FILE'S READER IS THE LIBRARY'S. tap_text dumps to $OUT/$1.xml and prints
# the tap point without tapping; tapt above taps a dump it was handed. The shim is those two library calls in that order,
# not a second copy of either, so a tree row whose label carries a '>' is read the same way every other row here reads it.
tap_text() { dump "$1" >/dev/null 2>&1 || return 1; text_attrs_tap "$OUT/$1.xml" "$2"; }
# THE EXPLORER IS PROVEN ON SCREEN BEFORE A ROW READS IT. In portrait the sidebar is a drawer, and the app comes back from
# the system picker with it closed: run 51444792330's fo-open.xml holds no sidebar node at all, so FO-OPEN's "sidebar 0,
# tree rows 0" was a reading of a shut drawer reported as an empty project. The header is the marker in both states - it
# renders `ws?.name ?: "No folder"` (MainActivity.kt:2665) - so it proves the drawer without deciding the question the row
# is about. Ctrl+B is the app's own tree toggle (the Welcome status line prints "Ctrl+B tree") and it is pressed only while
# the header is absent, because a toggle pressed on an open drawer would close it. The dumps here are lib/dump.inc.sh's,
# so the file this reads carries its own freshness proof.
tree_up() { # dump-name : 0 when the sidebar header is on screen
  local i
  for i in 1 2 3 4; do
    grep -Eq "text=\"(No folder|$FOLDER)\"" "$OUT/$1.xml" 2>/dev/null && return 0
    ctrl b; sleep 2; dump "$1" >/dev/null
  done
  return 1
}

# THE TREE READER, AND THE ONLY THING THAT DECIDES WHETHER A FILE IS IN THE TREE. It reads a node whose TEXT is exactly
# the name: the app renders a tree row as Text(row.name) (MainActivity.kt:1621), and a name that appears inside a longer
# string - a path in the status bar, a toast, the folder's own label - is not a row. FO-OPEN-CTL is what proves that.
# THE LINES COME FROM lib/text_attrs.inc.sh IN TEXT MODE, so the dump is parsed by the library's quote-aware reader and a
# row that publishes its name only in content-desc is not read as a tree row - which is the claim this reader makes.
tree_has_file() { # xml-path  name -> prints 1 when a node's own text is exactly name, and RETURNS the same answer
  # IT PRINTS AND IT RETURNS, AND BOTH SAY THE SAME THING. It used to print 1/0 and exit 0 either way, so the two call
  # sites that wrote `if ! tree_has ...` were testing the echo's status and not the answer: both branches were dead, the
  # picker was never taken off its root listing, and the row tapped a screen that had no folder row in it while its
  # evidence said the row had been there (run on fb431055: attempt 1 byte-identical to picker-dcim.xml, 167 nodes
  # against 167 boxes, 0 occurrences of the folder name, yet tree_has answered "present"). A reader whose answer is read
  # as a status is the same defect as a reader that answers about a file it never read.
  local side="$OUT/tree-$(basename "$1" .xml).textsrc.txt"
  if text_attrs_read "$1" "$side" text 2>/dev/null | grep -Fxq -- "$2"; then echo 1; return 0; fi
  echo 0; return 1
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
  # THE PAGE IS NOT CLEARED HERE ANY MORE, AND THAT IS THE POINT OF THE ROW. The open used to be measured on a screen
  # this harness had already cleared, so a build where the folder open does NOT take the Welcome page down read exactly
  # like one where it does. boot.xml is kept as the evidence that the page was up before the chord was pressed.
  dump boot >/dev/null
  sleep 1
}

# THE PICKER PASS. Each step either lands or leaves PICK_WHY naming the screen it saw, so the two measured rows write
# NO-SIGNAL with that reason instead of redding a build the harness never reached. The taps are by text, not by
# coordinates: the picker's layout is the system's and it changes between images.
saf_pick_folder() { # -> 0 when the picker finished on $FOLDER, 1 with PICK_WHY and PICK_STATE
  PICK_WHY=""
  # THE THREE STATES ARE NOT ONE, and the caller decides what each costs: REFUSED is the OS declining the location the
  # picker is standing on, ABSENT is a listing that was read and does not carry the folder, NOT-READ is a screen this leg
  # could not read at all. A row that said "never showed a row named $FOLDER" about a refusal sent its author looking for a
  # folder the OS had refused to list.
  PICK_STATE=""        # REFUSED | ABSENT | NOT-READ, set on every path that returns 1
  PICK_BACKED=0
  # THE PICKER REMEMBERS WHERE IT WAS, SO A ROW THAT ASSUMES A VIRGIN DEVICE ABSTAINS ON ANY RUNNER THAT HAS TOUCHED IT.
  # Measured on a6724940: the system picker opened inside Documents/kpproj from a previous session, the Download row the
  # step below looks for was not in the listing, and the row came back NO-SIGNAL on a build where the behaviour it
  # measures was present and failing. Its state is cleared first so the chord opens at the roots, and whether that
  # worked is recorded in the evidence rather than assumed: a runner where pm clear is refused says so and takes the
  # same path a person would, through the drawer.
  PICKER_STATE=cleared
  $ADB shell pm clear com.google.android.documentsui >/dev/null 2>&1 || PICKER_STATE="not-cleared (pm clear refused)"
  # THE COUNT BEFORE THE CHORD, so a grant earlier in the same run cannot answer for this one. Read from a command that
  # carries its own status: a logcat that did not answer is not a count of zero, and this row would then accept the first
  # line it saw as its own.
  PICK_RET0=$($ADB logcat -d -s KeyPort 2>/dev/null | grep -c 'folder.picker return result=path:' || true)
  $ADB shell input keycombination $CTRL $SHIFT ${K[o]} >/dev/null; sleep 3   # Ctrl+Shift+O = "File: Open Folder" (MainActivity.kt:347)
  local i
  for i in $(seq 1 25); do
    dump picker-open >/dev/null
    xml_has picker-open 'package="com.google.android.documentsui"' && break
    sleep 1
  done
  if ! xml_has picker-open 'package="com.google.android.documentsui"'; then
    PICK_WHY="the folder picker did not come up: picker-open.xml is not package=\"com.google.android.documentsui\" after 25s, so the chord opened nothing"
    PICK_STATE=NOT-READ
    return 1
  fi
  # THE PICKER OPENS WHERE IT LAST WAS, AND THAT IS NOT A DETERMINISTIC START. On a device whose last grant came from
  # Download it reopens inside it and draws "Can't use this folder" where the contents would be; on one whose last session
  # sat in Documents/kpproj it reopens there (measured on a6724940). Either way the opening screen may carry neither DCIM
  # nor the folder, so the row walks up to a screen that carries one of them - two presses at most - before it reads
  # anything as a listing. That bound is the decision: a refusal the row can walk out of is a waypoint and never a row, and
  # only a refusal it cannot leave is the precondition below.
  while [ "$PICK_BACKED" -lt 2 ] \
        && [ "$(tree_has picker-open DCIM)" != 1 ] \
        && [ "$(tree_has picker-open "$FOLDER")" != 1 ]; do
    PICK_BACKED=$((PICK_BACKED + 1))
    $ADB shell input keyevent 4; sleep 2; dump picker-open >/dev/null
  done
  if [ "$(tree_has picker-open DCIM)" != 1 ] && [ "$(tree_has picker-open "$FOLDER")" != 1 ] \
     && [ "$(picker_state "$OUT/picker-open.xml")" = REFUSED ]; then
    PICK_STATE=REFUSED
    PICK_WHY="the picker is standing on a location Android 11+ will not grant, $PICK_BACKED back press(es) did not leave it, and no screen it reached carries a DCIM row: $(picker_refusal_text "$OUT/picker-open.xml") (picker-open.xml)"
    return 1
  fi
  # DCIM is where the fixture is, because Download is a location Android 11+ refuses as a tree. The picker's own root
  # listing carries DCIM beside Documents and Download; the dump below has to carry the folder row itself.
  if [ "$(tree_has picker-open "$FOLDER")" != 1 ]; then
    # ENTER THE FOLDER'S PARENT, FROM THE DUMP THAT IS ON DISK. The picker opens on a root listing that carries the
    # parent as its own row, so the row taps that row in picker-open.xml - "DCIM" now, because the fixture lives where the
    # OS will grant a tree. The old code tapped "Show roots" and "Downloads" against picker-roots.xml, a file nothing ever
    # dumped - a tap aimed at a screen nobody had read - and it ran only when this branch was entered, which it never was
    # while tree_has's answer was read as a status. On fb431055 that left the picker on its root listing and the row
    # looking for the folder among the roots.
    if ! tapt picker-open '^DCIM$'; then
      PICK_STATE=ABSENT
      PICK_WHY="the picker carries no $FOLDER row and no DCIM row to enter after $PICK_BACKED back press(es) (picker-open.xml; it carries: $(texts picker-open | tr '\n' '|' | cut -c1-200))"
      return 1
    fi
    sleep 2; dump picker-dcim >/dev/null
  else
    cp "$OUT/picker-open.xml" "$OUT/picker-dcim.xml"
  fi
  # THE SCREEN CAN LAG THE TAP. The loop was written for DocumentsUI's Downloads index, and DCIM is not indexed - the
  # provider lists the directory straight off the filesystem, so the mkdir lag that redded gate run 50619265878 here is
  # gone. The loop stays because a tap on DCIM can land before its listing is drawn: three reads, three seconds apart, and
  # the last one is the one cited.
  tries=0
  while [ "$(tree_has picker-dcim "$FOLDER")" != 1 ] && [ "$tries" -lt 2 ]; do
    tries=$((tries+1)); sleep 3; dump "picker-dcim-$tries" >/dev/null 2>&1; cp "$OUT/picker-dcim-$tries.xml" "$OUT/picker-dcim.xml" 2>/dev/null
  done
  if [ "$(tree_has picker-dcim "$FOLDER")" != 1 ]; then
    PICK_STATE=ABSENT
    PICK_WHY="the picker showed a DCIM listing without a row named $FOLDER, over $((tries+1)) reads $((tries*3))s apart (picker-dcim.xml; it carries: $(texts picker-dcim | tr '\n' '|' | cut -c1-200))"
    return 1
  fi
  # THE DUMP THAT CARRIED THE ROW IS THE ONE JUDGED AND THE ONE CITED, AND THE WINDOW IS NAMED. This loop used to re-dump
  # into the same file between attempts, so its counts described the LAST screen rather than the one that had the row: run
  # 50481881507 reported "0 nodes carry that text" about a row tree_has had read two seconds earlier, and nothing in the
  # artifact could tell that apart from a dump of the wrong window - a picker is its own window, and a dump taken against
  # another one looks exactly like an unaddressable row (every node boxed, none carrying the label). Each attempt now keeps
  # its own dump, every number in the reason is read from that attempt's own file, and the focused window is captured when
  # all three fail.
  if ! grep -q 'package="com.google.android.documentsui"' "$OUT/picker-dcim.xml" 2>/dev/null; then
    PICK_STATE=NOT-READ
    PICK_WHY="picker-dcim.xml is not the picker's window (package=$(grep -o 'package="[^"]*"' "$OUT/picker-dcim.xml" 2>/dev/null | head -1 | sed 's/package="//;s/"$//'), not com.google.android.documentsui), so the row the tap would aim at is not in it - the roots taps above may have taken the screen elsewhere"
    return 1
  fi
  local try d xy pat
  local -a ATTPKG=() ATTNODES=() ATTBOXES=() ATTLABELS=() ATTPOINT=()
  pat="^$(printf '%s' "$FOLDER" | sed 's/[.[\*^$]/\\&/g')$"
  TAP_TRY=
  TAP_NOTE=
  for try in 1 2 3; do
    d="picker-dcim-$try"
    # ATTEMPT 1 IS THE DUMP tree_has JUST READ, byte for byte: the question "did the row it saw have a box" is a question
    # about that file, not about a fresh one taken after the answer changed.
    if [ "$try" = 1 ]; then cp "$OUT/picker-dcim.xml" "$OUT/$d.xml" 2>/dev/null
    else sleep 2; dump "$d" >/dev/null; fi
    ATTPKG[$try]=$(grep -o 'package="[^"]*"' "$OUT/$d.xml" 2>/dev/null | head -1 | sed 's/package="//;s/"$//')
    ATTNODES[$try]=$(grep -o '<node' "$OUT/$d.xml" 2>/dev/null | wc -l)
    ATTBOXES[$try]=$(grep -o 'bounds="' "$OUT/$d.xml" 2>/dev/null | wc -l)
    ATTLABELS[$try]=$(text_attrs_read "$OUT/$d.xml" "$OUT/$d.textsrc.txt" text 2>/dev/null | grep -Fxc -- "$FOLDER")
    if xy=$(text_attrs_tap "$OUT/$d.xml" "$pat"); then
      ATTPOINT[$try]=$xy
      # THE BAR IS ON TOP OF THE LIST, AND A ROW UNDER IT CANNOT BE TAPPED. Measured on emulator-5554 on 2026-12-26: the
      # `Download` row is [188,977][352,1028] and USE THIS FOLDER is [37,891][2363,1017], so a tap on that row lands on the
      # bar - which grants whatever the picker is already standing in, and is how kp_saf_split was granted on a run that
      # meant kpproj. The bar's own top is read from the same dump, never a constant: the bar's height is the image's.
      _bar=$(saf_bar_top "$OUT/$d.xml") || _bar=""
      if [ -n "$_bar" ] && [ "${xy#* }" -ge "$_bar" ]; then
        ATTPOINT[$try]="none (under the USE THIS FOLDER bar: row centre y ${xy#* }, bar top $_bar)"
        ATTUNDER=$(( ${ATTUNDER:-0} + 1 ))
        $ADB shell input swipe "${xy%% *}" "$((_bar - 60))" "${xy%% *}" "$((_bar - 500))" 300; sleep 1
        continue
      fi
      TAP_TRY=$try
      [ "$try" -gt 1 ] && TAP_NOTE="; the folder row was tapped on attempt $try of 3 ($d.xml)"
      $ADB shell input tap $xy; sleep 1.5
      break
    fi
    ATTPOINT[$try]=none
  done
  if [ -z "$TAP_TRY" ]; then
    local i att="" verdict focus
    for i in 1 2 3; do
      att="$att$([ "$i" -gt 1 ] && printf '; ')attempt $i ($OUT/picker-dcim-$i.xml): package=${ATTPKG[$i]:-none}, ${ATTNODES[$i]:-0} node(s) against ${ATTBOXES[$i]:-0} box(es), ${ATTLABELS[$i]:-0} node(s) carry that exact text, tap point ${ATTPOINT[$i]:-none}"
    done
    # THE FOCUSED WINDOW IS IN THE EVIDENCE, because the next reader must not have to guess between "wrong window" and "a row
    # this reader cannot address": dumpsys names what had focus while the picker was up.
    # THE FOCUS LINE IS TAKEN FROM A COMMAND THAT CARRIES IT, AND THE CELL SAYS WHICH. `dumpsys window` on this emulator
    # returns WindowStateAnimator lines and no mCurrentFocus at all (fb431055's picker-windows.txt: twelve of them, no
    # focus line), so the row now asks `dumpsys window windows` and falls back to `dumpsys activity activities`, and the
    # reason names the one that answered.
    { $ADB shell dumpsys window windows 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp'
      $ADB shell dumpsys activity activities 2>/dev/null | grep -E 'mResumedActivity|topResumedActivity' | head -3
      $ADB shell dumpsys window 2>/dev/null | grep -E 'Window #' | head -6; } > "$OUT/picker-windows.txt" 2>/dev/null
    focus=$(grep -m1 'mCurrentFocus' "$OUT/picker-windows.txt" 2>/dev/null | sed 's/^ *//'); FOCUS_SRC=mCurrentFocus
    [ -n "$focus" ] || { focus=$(grep -m1 -E 'mResumedActivity|topResumedActivity' "$OUT/picker-windows.txt" 2>/dev/null | sed 's/^ *//'); FOCUS_SRC=mResumedActivity; }
    [ -n "$focus" ] || FOCUS_SRC="neither mCurrentFocus nor mResumedActivity readable"
    if [ "${ATTLABELS[1]:-0}" -gt 0 ] && [ "${ATTNODES[1]:-0}" = "${ATTBOXES[1]:-0}" ]; then
      verdict="the first attempt carries the label and every node in it carries a box, so the tap reader failed on a node it should have been able to address - that is the reader's bug and not the picker's"
    elif [ "${ATTLABELS[1]:-0}" -eq 0 ]; then
      verdict="the first attempt - the dump tree_has read as carrying the row - does not carry that text at all, so the screen changed between the read and the tap"
    else
      verdict="the first attempt carries the label but ${ATTNODES[1]:-0} node(s) against ${ATTBOXES[1]:-0} box(es) means the dump itself is incomplete, and a tap needs a box"
    fi
    PICK_WHY="the picker showed a $FOLDER row but no attempt could be turned into a tap: $att; focused window: ${focus:-not readable} (from $FOCUS_SRC, picker-windows.txt); $verdict"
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
    tapt_effect picker-confirm '^(ALLOW|Allow)$' || true; sleep 2
  fi
  dump picker-done >/dev/null
  if xml_has picker-done 'package="com.google.android.documentsui"'; then
    PICK_WHY="the picker still holds the screen after USE THIS FOLDER (picker-done.xml), so the result was never delivered to the app"
    return 1
  fi
  # THE PICKER LEAVING IS NOT THE GRANT. On 2026-12-26 three attempts in a row returned result=path:primary:Download/
  # kp_saf_split while this row believed it had granted $FOLDER, so every row below measured an empty editor and the
  # ledger said the product failed. The app logs the path it granted, so the row reads it: lib/saf_folder.inc.sh is
  # openfile.inc.sh's contract for a folder, and its refusal names the path that did come back.
  if ! saf_read_back "$FOLDER" "${PICK_RET0:-0}"; then
    PICK_WHY="USE THIS FOLDER was tapped and the picker left the screen, but the grant is not this row's: $SAF_WHY"
    return 1
  fi
  PICK_RET="$SAF_RET"
  return 0
}

install_or_stop "$APK"
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
# THE FIXTURE IS BUILT ON THE DEVICE AND READ BACK. A push that landed nothing would make every row below a statement
# about an empty folder, so the folder's own listing is the precondition and the file beside it is the parent marker.
# THE OLD LOCATION IS CLEARED TOO. A previous run left the fixture in Download; a tree rooted at DCIM would never list
# it, but a leg that read the wrong directory would, and the cleanup is one line against a stale answer.
$ADB shell rm -rf "/sdcard/Download/$FOLDER" "/sdcard/Download/$PARENT_ONLY" >/dev/null 2>&1
$ADB shell rm -rf "$FIXTURE_DIR/$FOLDER" "$FIXTURE_DIR/$PARENT_ONLY" >/dev/null 2>&1
$ADB shell mkdir -p "$FIXTURE_DIR/$FOLDER/sub" >/dev/null 2>&1
printf 'value = 1\n' > "$OUT/a.py"; printf 'value = 2\n' > "$OUT/b.py"; printf 'value = 3\n' > "$OUT/c.py"; printf 'parent = 1\n' > "$OUT/$PARENT_ONLY"
$ADB push "$OUT/a.py" "$FIXTURE_DIR/$FOLDER/a.py" >/dev/null 2>&1
$ADB push "$OUT/b.py" "$FIXTURE_DIR/$FOLDER/b.py" >/dev/null 2>&1
$ADB push "$OUT/c.py" "$FIXTURE_DIR/$FOLDER/sub/c.py" >/dev/null 2>&1
$ADB push "$OUT/$PARENT_ONLY" "$FIXTURE_DIR/$PARENT_ONLY" >/dev/null 2>&1
FIXLIST=$($ADB shell ls "$FIXTURE_DIR/$FOLDER" 2>/dev/null | tr -d '\r' | tr '\n' ' ')
# A FIXTURE THAT CANNOT BE BUILT IS THE FIXTURE, NOT THE ROWS. This path used to write a NO-SIGNAL row and exit 2, so the
# gate read "the row set failed" and the ledger read "nothing was measured" - both true and neither actionable. The row
# is named FO-FIXTURE and it is a FAIL with the listing that produced it, so the verdict says which layer broke.
case "$FIXLIST" in *a.py*b.py*) echo "| FO-FIXTURE | the fixture folder carries a.py and b.py | PASS | ls $FIXTURE_DIR/$FOLDER read '$FIXLIST' |" >> "$OUT/results.md"
  # A FIXTURE THAT DID NOT LAND IS NOT A PRODUCT FAIL, AND IT IS NOT AN EXIT 0 EITHER. It used to write FAIL and exit 0:
  # the reader got a red for the harness's own push, and the job got a green for a leg that had measured nothing. It is a
  # precondition - the row names what the device read - and the exit is 2, which is what exit_tail says about a run that
  # could not judge the build.
  ;; *) precondition_row FO-FIXTURE "the fixture folder carries a.py and b.py" "the push did not land: ls $FIXTURE_DIR/$FOLDER read '$FIXLIST', so no row below had a subject"; kill $LCPID; exit 2 ;; esac

# ===== FO-OPEN and FO-FILE: ONE PICKER PASS, TWO ROWS. A second pass would double the cost and the risk of a picker
# that does not come up, and the second row reads the screen the first one left: the tree it just opened. =====
# THE PARENT MARKER IS THE POINT of FO-OPEN. DCIM holds the file beside the folder; a tree that lists it is rooted at
# DCIM, which is what a dropped or misdelivered picker result looks like from the screen.
# THE APP'S OWN LINE IS THE WITNESS THE DUMP CANNOT GIVE. A dump can carry a sidebar and tree rows and still not say
# whether the app received the tree the picker returned - and the whole folder-open family of harness bugs reads exactly
# that way, a screen that looks right for the wrong reason. The app says it in one line when it does: openFolder's
# clearWelcomeForTree writes "welcome.close reason=tree" (MainActivity.kt:3965), the same call that takes the page down.
# The mark is taken before the open, so the row reads a line THIS open wrote and not one an earlier step left in the log.
FO_LOG0=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null); FO_LOG0=${FO_LOG0:-0}
app_start
# THE PRECONDITION IS "THE PAGE WAS UP BEFORE THE CHORD", and it is read from the dump app_start took. Without it the row
# cannot tell "the open took the page down" from "there was no page", and a build that never showed the page would pass
# the assertion below by having nothing to clear.
# THE PRECONDITION IS A READING OR IT IS NOT A PRECONDITION. A boot.xml that was never written, one that was written empty,
# and one that was read with no matching node all used to reach the row as 0, and 0 is the state that lets it proceed.
if ! count_occurrences "$OUT/boot.xml" "Don.t show this again"; then
  WELCOME_UP=0; WELCOME_UNREAD="$LC_WHY"
else
  WELCOME_UP=$LC_N; WELCOME_UNREAD=""
fi
# THE FEATURE COLUMN CARRIES THE FEATURE, AND THE REASON GOES IN THE EVIDENCE COLUMN. Five calls in this block passed a
# reason as the feature text with the dump name alone as the evidence: the ledger then reads "| FO-OPEN | the explorer
# never came on screen ... | MANUAL | fo-open.xml |", so a reader sees a reason where the row's subject should be and a
# file name where the reason should be. The reason was never lost - it was in the wrong column - which is why nothing
# red'd, and it is the same shape as the sites that put a sentence in the status slot.
GRANT_OK=0   # 1 only when the picker pass above finished on $FOLDER; the tree rows stand on it (guard below)
if [ -n "$WELCOME_UNREAD" ]; then
  WELCOME_WHY="NO-SIGNAL: the app's first screen could not be read ($WELCOME_UNREAD), so whether the folder open takes that page down was not measured"
  resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project, and the open takes the Welcome page down with it" 0 "$WELCOME_WHY; evidence: boot.xml"
  resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 "not run: $WELCOME_WHY; evidence: boot.xml"
elif [ "$WELCOME_UP" -eq 0 ]; then
  WELCOME_WHY="NO-SIGNAL: the app's first screen did not carry the Welcome page ('Don't show this again' nodes in boot.xml: 0), so whether the folder open takes that page down was not measured"
  resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project, and the open takes the Welcome page down with it" 0 "$WELCOME_WHY; evidence: boot.xml"
  resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 "not run: $WELCOME_WHY; evidence: boot.xml"
elif saf_pick_folder; then
  GRANT_OK=1
  sleep 3; dump fo-open >/dev/null
  # THE PAGE STILL BEING THERE IS A FAIL, NOT A MISSING STATE. The open was accepted - the picker finished on the folder -
  # so a screen that still shows the Welcome page is the app failing to take it down. That is the regression this row
  # exists for, and it is the only branch here that reds on a page rather than on a missing tree.
  if ! count_occurrences "$OUT/fo-open.xml" "Don.t show this again"; then
    WELCOME_LEFT=0; FO_UNREAD="$LC_WHY"
  else
    WELCOME_LEFT=$LC_N; FO_UNREAD=""
  fi
  if [ -n "$FO_UNREAD" ]; then
    resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project, and the open takes the Welcome page down with it" 0 "the dump taken after the open could not be read ($FO_UNREAD), so whether the page went down was not measured; evidence: boot.xml, picker-done.xml"
    resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 "not run: the dump after the open could not be read ($FO_UNREAD); evidence: fo-open.xml"
  elif [ "$WELCOME_LEFT" -gt 0 ]; then
    res FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project: the picker finished on ${FOLDER} and the app came back, but its own window still carries the Welcome page ('Don't show this again' nodes: $WELCOME_LEFT), so the open did not take the page down" 0 \
      "boot.xml (the page before the chord), fo-open.xml (the page after it), picker-done.xml; picker state before the chord: $PICKER_STATE"
    resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 "not run: the Welcome page was still on screen after the folder open, so no tree was there to open a.py from; evidence: fo-open.xml"
    # (the picker's own state is named in FO-OPEN's evidence below)
    shot fo-open
  elif ! tree_up fo-open; then
    # A DRAWER THAT NEVER OPENED IS THE MISSING STATE, NOT A PRODUCT VERDICT: the folder may well have become the project
    # behind a shut drawer and this row cannot see it. Naming it is the difference between "nothing measured" and "the
    # product lost the folder".
    TREE_WHY="the explorer never came on screen after the picker (4 Ctrl+B presses; fo-open.xml carries no sidebar header, so it was a shut drawer and not an empty project), so whether the chosen folder became the project was not measured; the app named $(panel_named "$OUT/logcat-full.txt") when its window last took focus, so the section it was on is named rather than inferred from the rail"
    resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project, and the open takes the Welcome page down with it" 0 "$TREE_WHY; evidence: fo-open.xml"
    resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 "not run: $TREE_WHY; evidence: fo-open.xml"
    shot fo-open
  else
  shot fo-open
  SIDE=$(sidebar_has fo-open)
  A=$(tree_has fo-open a.py); B=$(tree_has fo-open b.py); P=$(tree_has fo-open "$PARENT_ONLY")
  # THE LINE THE APP WRITES WHEN IT RECEIVES THE TREE, read from the mark taken before the open. It is the positive half:
  # the dump below can show a sidebar and rows without saying the app got the result, and the harness has spent whole runs
  # reading its own mistake in the product's language. A row that asserts only the dump has no witness for the grant.
  # THE READ IS PART OF THE ROW, NOT A PRELUDE TO IT. A log that is missing or empty would make the count 0, and the row
  # would then report the app as never having received the tree - a product fact nobody observed. So the read is tested
  # before anything judges on it, and its failure is the row's own NO-SIGNAL in the words of the file it could not read.
  if [ -s "$OUT/logcat-full.txt" ]; then
    TREE_LOG=$(tail -n +$((FO_LOG0+1)) "$OUT/logcat-full.txt" | grep -c 'welcome.close reason=tree')
  else
    TREE_LOG=""
  fi
  if [ -z "$TREE_LOG" ]; then
    resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project, and the open takes the Welcome page down with it" 0 "the run's own log ($OUT/logcat-full.txt) is missing or empty, so the app's 'welcome.close reason=tree' line was never read: the dump still shows what the screen held (sidebar '${FOLDER}' $SIDE, tree rows a.py $A b.py $B), but nothing here says the app received the tree, and a count of 0 would be this row's own failed read rather than the app's silence; evidence: fo-open.xml"
  else
    res FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project, and the open takes the Welcome page down with it: the app's own line says it received the tree ('welcome.close reason=tree' $TREE_LOG time(s) after line $FO_LOG0 of this run's log, MainActivity.kt:3965), the sidebar names '${FOLDER}' ($SIDE), the tree lists a.py ($A) and b.py ($B) and not the parent's own $PARENT_ONLY ($P), and the page was up in boot.xml and is gone from fo-open.xml: 'Don't show this again' nodes $WELCOME_UP -> $WELCOME_LEFT$TAP_NOTE" \
      $([ "$SIDE" = 1 ] && [ "$A" = 1 ] && [ "$B" = 1 ] && [ "$P" = 0 ] && [ "$TREE_LOG" -ge 1 ] && echo 1 || echo 0) \
      "picker-open.xml picker-dcim.xml picker-dcim-$TAP_TRY.xml picker-inside.xml picker-done.xml fo-open.xml fo-open.png logcat-full.txt; picker state before the chord: $PICKER_STATE"
  fi
  # FO-FILE IS A VERDICT ONCE THE PICKER HAS FINISHED. The folder was chosen and the app came back to its own screen, so
  # a tree with no a.py row in it is the product not listing the folder it was given - not a harness gap. That is the
  # difference between this branch and the NO-SIGNAL below it, where the picker never reached a folder at all.
  # THE FILE IS FOUND BY SCROLLING, NOT BY HOPING a.py IS ABOVE THE FOLD. The bare tapt measured whether the row happened
  # to be on screen, and its else branch then blamed the product - "the tree the app shows after a folder is chosen
  # carries no row for the file that is in it" - for what may have been a list that never scrolled. tree_pick separates
  # the two: a list that ENDED without the row is the product not listing the file (a FAIL, as before), and a list still
  # moving when the swipe bound ran out is this row's own reach (NO-SIGNAL, with the count).
  if tree_pick a.py 8; then
    sleep 3; dump fo-file >/dev/null; shot fo-file
    C=$(texts fo-file | grep -c '^value = 1$'); ST=$(status fo-file)
    # THE TEXT AND THE CURSOR, BOTH. The fixture's line proves the bytes reached the screen; the editor's own 'Ln n, Col m'
    # proves an editor is in front of the person with a caret in it, which is the half a dump carrying the text alone
    # cannot give - a preview or a diff view would answer the first and not the second.
    res FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes ('value = 1' node: $C) and the editor's own cursor line in front of it (status '${ST:-none}')" \
      $([ "$C" -ge 1 ] && [ -n "$ST" ] && echo 1 || echo 0) "fo-file.xml fo-file.png"
  elif [ "${TREE_WHY#*the list ended}" != "$TREE_WHY" ] && [ "${B:-0}" -ge 1 ]; then
    # A LIST THAT ENDED IS ONLY THE PRODUCT'S ANSWER IF THE DUMP IT ENDED ON IS A SCREEN. Two identical dumps is what
    # tree_pick reads as "the list stopped", and two EMPTY dumps are identical too: a stale or failed dump would end the
    # loop on its first pass and this branch would then say the app does not list a file it lists. So the FAIL also
    # requires the same dump to carry the folder's other file - b.py is in the tree, a.py is not, and that is a list that
    # was read. Without it the row abstains, which is the branch below.
    res FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 \
      "no tree row named a.py could be tapped after the picker finished on $FOLDER (fo-open.xml): the tree's own list ended without it while the same dump lists b.py ($B) and not the parent's own $PARENT_ONLY ($P), so the tree the app shows after a folder is chosen carries no row for the file that is in it and there was nothing to open ($TREE_WHY)"
  else
    resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" 0 \
      "not measured: $TREE_WHY${B:+; the dump the tree was read from lists a.py $A and b.py $B, and a FAIL here would need b.py in a dump that was really taken} - this row cannot tell a tree that does not list a.py from a list it never reached, and it does not blame the product for either; the dumps it took are tp0.xml onward"
  fi
  fi
else
  # A REFUSAL THE ROW COULD NOT WALK OUT OF IS A PRECONDITION, NOT A NO-SIGNAL AND NOT A PRODUCT FAIL. The picker pass
  # backed out twice before this branch, so the screen still carrying the OS refusal is the OS declining every location the
  # row could reach: nothing was listed, no folder was chosen, and no row below had a subject. The exit is 2 for the reason
  # exit_tail gives - the code reports whether the run measured, not what it found - and the cell names the screen it
  # stuck on, because "the OS refused" without the sentence and the dump is the twenty-minute search this state replaced.
  if [ "${PICK_STATE:-}" = REFUSED ]; then
    precondition_row FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project" "$PICK_WHY; the app named $(panel_named "$OUT/logcat-full.txt") when its window last took focus; evidence: picker-open.xml"
    resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" "not run: $PICK_WHY; evidence: picker-open.xml"
    kill $LCPID 2>/dev/null
    exit 2
  fi
  # THE SECTION IS NAMED HERE TOO, because this is the path the run that raised this question took: a picker that did not
  # come up while the app sat on its first screen reads the same as one that came up and lost the result unless the cell
  # says which section the app was on.
  resn FO-OPEN "Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project" "$PICK_WHY; the app named $(panel_named "$OUT/logcat-full.txt") when its window last took focus"
  resn FO-FILE "the tree row for a.py opens it in the editor with the fixture's own bytes" "not run: $PICK_WHY; the app named $(panel_named "$OUT/logcat-full.txt") when its window last took focus"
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

# ===== F03-TREE-KB-*: Ctrl+B, and the tree's keyboard, which F03 claims and nothing measured =====
# F03's first criterion is "Ctrl+Shift+O picks a folder; Ctrl+B shows tree; arrows/Enter expand and open". The folder half
# is FO-OPEN's and FO-FILE's. The tree half had no row anywhere on this tree: TREE is a touch tap, R03's T03-* are file
# operations driven from a tree that already holds the keyboard, AB1/AB4 and SB1/SB2 judge the sidebar's sections and its
# touch box, and R15's rows are tablet layout. Each row below asserts one clause of that sentence and nothing else.
#
# THE READERS ARE THE APP'S OWN STATEMENTS, NOT THE HARNESS'S MEMORY.
#   tree_order   the tree's rows in screen order: a node whose TEXT is exactly a fixture name inside the sidebar's own
#                column, the column's right edge being the folder header's own right edge. That column test is what keeps
#                the tab carrying 'a.py' after the file opens from being read as a tree row, and it is why the row does not
#                count DOWNs against a list it assumed: the count comes from the order the app itself drew.
#   tk_marker    the sidebar header renders "  ◀" only while Focus.TREE (MainActivity.Sidebar), so this says which part
#                holds the keyboard rather than the harness remembering a chord it pressed.
#   status_of / doc_line  the editor's own status line and its own first line. The fixture writes 'value = 1' in a.py,
#                'value = 2' in b.py and 'value = 3' in sub/c.py, so which document is on the screen is the app's text.
#
# WHAT THE PRODUCT DOES, AND WHY THE ROWS ARE SHAPED THIS WAY. Ctrl+B toggles the sidebar and leaves the keyboard where it
# was (MainActivity.toggleSidebar); the arrows reach the tree only once the tree holds the keyboard, and Ctrl+Shift+E is
# the chord that gives it to the tree (MainActivity.focusTree, the chord AB5 names). So SHOW and HIDE measure that chord,
# and MOVE/ENTER/EXPAND press the focus chord first and READ the marker before driving: a leg whose marker is 0 writes
# NO-SIGNAL naming it, because a row that pressed a chord and assumed it landed would be judging its own assumption.
# Opening a file from the tree closes the sidebar on a phone-width screen (closeOverlaySidebar), so a leg that needs the
# tree back presses the focus chord again; the cells say the close happened and do not charge it to the row.
tree_order() { # dump-name -> the fixture's tree rows in screen order, one per line; nothing when the tree is not shown
  python3 - "$OUT/$1.xml" "$FOLDER" a.py b.py sub c.py <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
folder, names = sys.argv[2], set(sys.argv[3:])
nodes = []
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n); b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not (t and b):
        continue
    nodes.append((html.unescape(t.group(1)).strip(),) + tuple(int(v) for v in b.groups()))
# A ROW IS BELOW THE HEADER, AND THAT IS THE ONLY THING THAT MAKES IT A ROW. The first cut asked whether the node sat
# inside the sidebar's own column, taking the header's right edge as the column - and on a phone-width screen the sidebar
# FLOATS OVER the editor (MainActivity.closeOverlaySidebar says so in its own comment), so the tab strip is laid out at
# x=0 underneath it and every open tab passed the column test. Run 50778676536's own EXPAND cell showed it: the order read
# 'a.py b.py sub a.py b.py', which is two tabs and then three tree rows, and a tree cannot hold a.py twice. The header is
# the top of the sidebar, so a tree row starts at or below its bottom edge and a tab, which is level with it, does not.
header = None
for t, x1, y1, x2, y2 in nodes:
    if t == folder or t == folder + '  \u25c0':
        header = (y1, y2)
if header is None:
    raise SystemExit(0)
rows = [(y1, t) for t, x1, y1, x2, y2 in nodes if y1 >= header[1] and t in names]
for y, t in sorted(rows):
    print(t)
PYX
}
tk_unique() { # dump-name -> 1 when every fixture name in the tree's order appears at most once
  local order dups
  order=$(tree_order "$1")
  dups=$(printf '%s\n' "$order" | grep -v '^$' | sort | uniq -d | wc -l)
  [ "${dups:-0}" -eq 0 ] && echo 1 || echo 0
}
tk_idx() { # dump-name name -> the row's index in the tree's own order, or exit 1 when it is not a row
  local i=0 n
  while IFS= read -r n; do
    [ "$n" = "$2" ] && { echo "$i"; return 0; }
    i=$((i + 1))
  done <<< "$(tree_order "$1")"
  return 1
}

# THE COUNT IS TAKEN OVER THE ORDER, ONE ROW PER LINE, NEVER OVER A JOINED STRING. An anchored pattern run against
# "sub c.py a.py b.py" - the same rows joined with spaces - matches nothing, so a count written that way reads 0 in every
# state and no row built on it can fail. It is a function rather than an inline grep so the control below can feed it a
# world where the row IS there, which is the world that was missing when the row redded a product that had published it.
tk_rows_matching() { # an order (one row per line), a row name -> how many rows are exactly that name
  printf '%s\n' "$1" | grep -c -x -- "$2"
}
tk_marker() { # dump-name -> 1 when the sidebar header carries the tree-focus marker, read from that dump
  text_attrs_read "$OUT/$1.xml" "$OUT/$1.marker.txt" text 2>/dev/null | grep -Fxq -- "$FOLDER  ◀" && echo 1 || echo 0
}
status_of() { # dump-name -> the editor's own "Ln x, Col y" from that dump
  text_attrs_read "$OUT/$1.xml" "$OUT/$1.status.txt" text 2>/dev/null | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1
}
doc_line() { # dump-name -> the editor's own first line, which identifies the document on screen
  text_attrs_read "$OUT/$1.xml" "$OUT/$1.doc.txt" text 2>/dev/null | grep -Fx -m1 -e 'value = 1' -e 'value = 2' -e 'value = 3'
}
tk_key() { # a key from the map below, pressed once
  local _k="${K[$1]:-}"
  [ -n "$_k" ] || { echo "harness: tk_key has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }
  $ADB shell input keyevent "$_k"; sleep 0.6
}
tk_tree() { # put the keyboard in the tree and wait for the panel: Ctrl+Shift+E
  cshift e; sleep 2
}
tk_leg() { # dump-name  downs  ups : HOME, that many DOWNs, that many UPs, Enter, then the editor's own first line
  tk_tree; tk_key home
  local i
  for i in $(seq 1 "${2:-0}"); do tk_key down; done
  for i in $(seq 1 "${3:-0}"); do tk_key up; done
  tk_key enter; sleep 3
  dump "$1" >/dev/null; shot "$1"
  doc_line "$1"
}

# THE TREE ROWS STAND ON THE GRANT. Run fo-main read these cells on a screen the picker still held: tk-show-after.xml
# and tk-focus-neg.xml carry "USE THIS FOLDER" and Android's "To protect your privacy, choose another folder", the app
# never got the folder, and every tree row came back FAIL with rows '' - a screen the harness never reached reported as
# a product finding. When the grant did not land, these rows abstain naming the picker's own reason.
if [ "$GRANT_OK" != 1 ]; then
  # THE STOP IS A LIBRARY CALL, SO A HOST TEST CAN DRIVE IT. It writes the eight rows below, counts every NO-SIGNAL row in
  # the ledger, prints the sentence with that count and the reason, and answers 2 - and grant_stop_selftest.sh runs the same
  # function against a ledger it writes, because this leg cannot be run without a device and a fixture that runs once by
  # hand is not a test.
  # A REASON THAT IS EMPTY IS NOT A REASON, and the pass that returned without one is named rather than left blank: a cell
  # ending in "no tree was on screen: " reads as a cell that was cut off, and a reader of a log with no reason wants to know
  # which step to look at.
  # THE EXIT IS 2, AND IT USED TO BE 0. A run that wrote ten NO-SIGNAL rows and no PASS row exited 0, which skips
  # lib/exit_tail.inc.sh entirely - so the leg that measured nothing was the one leg whose code said it was fine, and a
  # caller reading the exit could not tell it from a run that measured. The 127 case on 2026-12-26 was bad and honest: it
  # exited 2 and said adb could not be run. This one wrote the same kind of ledger and said the opposite of it.
  grant_stop "${PICK_WHY:-}" saf_pick_folder \
    F03-TREE-KB-SHOW F03-TREE-KB-MOVE F03-TREE-KB-FOCUS F03-TREE-KB-HIDE F03-TREE-KB-ENTER F03-TREE-KB-EXPAND \
    F03-RESTART-WELCOME-DOOR F03-RESTART-WELCOME-NEVER
  _grant_rc=$?
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit "$_grant_rc"
fi

# ---------- F03-TREE-KB-SHOW ----------
# The chord is a toggle, so the row reads its own precondition rather than assuming it: the tree has to be hidden before
# the press that is being measured. On this profile the sidebar closed itself when FO-FILE opened a.py from it. If it is
# still open (a wider screen), the row presses the chord once to hide it and the cell says the measurement is the second
# press, because a cell that hid the tree and then claimed the first press showed it would be describing a different
# press than the one it made.
dump tk-pre >/dev/null
TK_PRE=$(tree_order tk-pre | tr '\n' ' ')
SHOW_NOTE=""
if [ -n "$TK_PRE" ]; then
  ctrl b; sleep 2
  SHOW_NOTE="; the sidebar was already open when this row began (rows: ${TK_PRE% }), so the chord was pressed once to hide it and the show below is the second press"
fi
dump tk-show-before >/dev/null; shot tk-show-before
SHOW_BEFORE=$(tree_order tk-show-before | tr '\n' ' ')
ctrl b; sleep 2
dump tk-show-after >/dev/null; shot tk-show-after
SHOW_AFTER=$(tree_order tk-show-after | tr '\n' ' ')
SHOW_SIDE=$(sidebar_has tk-show-after)
f03_tree_show_ok() { # $1 rows before, $2 rows after, $3 the header names the folder (1/0)
  [ -z "$1" ] || { echo 0; return; }
  [ -n "$2" ] || { echo 0; return; }
  [ "$3" = 1 ] || { echo 0; return; }
  echo 1
}
res F03-TREE-KB-SHOW "Ctrl+B shows the tree with the project in it: the tree was not on the screen before the chord (rows: '${SHOW_BEFORE% }') and its own rows are there after it (rows: '${SHOW_AFTER% }'), under the header that names $FOLDER ($SHOW_SIDE)$SHOW_NOTE" \
  "$(f03_tree_show_ok "$SHOW_BEFORE" "$SHOW_AFTER" "$SHOW_SIDE")" \
  "tk-pre.xml tk-show-before.xml tk-show-before.png tk-show-after.xml tk-show-after.png"

# ---------- F03-TREE-KB-FOCUS ----------
# The chord that gives the tree the keyboard, measured with both halves. The negative half is what makes it a measurement
# and not a restatement: the state the SHOW row left behind is the tree ON THE SCREEN with the keyboard still in the
# editor - that is what Ctrl+B alone does - and the app's own focus marker is absent there and present only after
# Ctrl+Shift+E. Without the negative half a row could pass on a build that drew the marker always, which is the same
# defect as a row that cannot fail. This is the claim four other rows stand on: if the chord stops focusing the tree, this
# row is the one that goes red and names the marker it read, instead of four rows going quiet.
dump tk-focus-neg >/dev/null; shot tk-focus-neg
FOCUS_ROWS=$(tree_order tk-focus-neg | tr '\n' ' ')
FOCUS_NEG=$(tk_marker tk-focus-neg)
cshift e; sleep 2
dump tk-focus-pos >/dev/null; shot tk-focus-pos
FOCUS_POS=$(tk_marker tk-focus-pos)
f03_tree_focus_ok() { # $1 the tree's rows on the screen, $2 the marker after Ctrl+B alone, $3 the marker after Ctrl+Shift+E
  [ -n "$1" ] || { echo 0; return; }
  [ "$2" = 0 ] || { echo 0; return; }
  [ "$3" = 1 ] || { echo 0; return; }
  echo 1
}
res F03-TREE-KB-FOCUS "Ctrl+Shift+E puts the keyboard in the tree, and Ctrl+B alone does not: with the tree already on the screen (rows '${FOCUS_ROWS% }') the sidebar header carried no focus marker after the Ctrl+B that showed it ($FOCUS_NEG) and carried it after Ctrl+Shift+E ($FOCUS_POS)" \
  "$(f03_tree_focus_ok "$FOCUS_ROWS" "$FOCUS_NEG" "$FOCUS_POS")" \
  "tk-focus-neg.xml tk-focus-neg.png tk-focus-pos.xml tk-focus-pos.png"

# ---------- F03-TREE-KB-MOVE ----------
# THE SELECTION IS NOT IN THE ACCESSIBILITY TREE - the row paints it as a background - so the row reads it through the one
# thing Enter does with it: the file that opens. Same chord, same tree, two DOWN counts, two different documents; then a
# DOWN past a row and an UP back to it, which is the only leg that can tell UP from a no-op. The index each leg drives to
# is read from the app's own row order in the same dump the marker came from, not assumed from the fixture.
tk_tree; dump tk-move-focus >/dev/null; shot tk-move-focus
MOVE_MARK=$(tk_marker tk-move-focus)
MOVE_ORDER=$(tree_order tk-move-focus | tr '\n' ' ')
IA=$(tk_idx tk-move-focus a.py || true); IB=$(tk_idx tk-move-focus b.py || true)
MOVE_UNIQ=$(tk_unique tk-move-focus)
if [ -n "$IA" ] && [ -n "$IB" ] && [ "$IB" -eq $((IA + 1)) ]; then MOVE_ADJ=1; else MOVE_ADJ=0; fi
L1=$(tk_leg tk-move-a "$IA" 0)
L2=$(tk_leg tk-move-b "$IB" 0)
L3=$(tk_leg tk-move-c "$IB" 1)
f03_tree_move_ok() { # $1 the focus marker, $2 the document Enter opened at a.py's row, $3 at b.py's row, $4 after DOWN past b.py then UP, $5 1 when b.py sits directly below a.py, $6 1 when no fixture name appears twice in the order the drive was built from
  [ "$1" = 1 ] || { echo 0; return; }
  [ "$5" = 1 ] || { echo 0; return; }
  [ "$6" = 1 ] || { echo 0; return; }
  [ -n "$2" ] && [ -n "$3" ] && [ -n "$4" ] || { echo 0; return; }
  [ "$2" != "$3" ] || { echo 0; return; }
  [ "$4" = "$2" ] || { echo 0; return; }
  echo 1
}
if [ "$MOVE_MARK" != 1 ]; then
  resn F03-TREE-KB-MOVE "arrows move the tree's selection, DOWN to the next row and UP back to it, read from the file Enter then opens" \
    "the tree never took the keyboard: after Ctrl+Shift+E the sidebar header carried no focus marker (tk-move-focus.xml), so the arrows were never addressed to the tree and nothing about them was measured; tree rows read: ${MOVE_ORDER:-none}"
else
  res F03-TREE-KB-MOVE "arrows move the tree's selection: DOWN from a.py's row (index ${IA:-?}) to b.py's row (index ${IB:-?}) opens '${L2:-nothing}' where the same Enter at a.py's row opened '${L1:-nothing}', and DOWN past b.py then UP opens '${L3:-nothing}' again; the tree held the keyboard throughout (marker $MOVE_MARK, rows '${MOVE_ORDER% }', b.py directly below a.py $MOVE_ADJ, every name once $MOVE_UNIQ)" \
    "$(f03_tree_move_ok "$MOVE_MARK" "$L1" "$L2" "$L3" "$MOVE_ADJ" "$MOVE_UNIQ")" \
    "tk-move-focus.xml tk-move-focus.png tk-move-a.xml tk-move-b.xml tk-move-c.xml"
fi

# ---------- F03-TREE-KB-ENTER ----------
# Enter on the selected file row: the document that comes up is the row's own file, read from the editor's own first line
# ('value = 1' is a.py's), and a node carrying the file's name is on the screen after the open. On this profile the tree
# closes when a file opens from it, so that node is the tab and not a tree row - the cell says which profile it assumes.
tk_tree; dump tk-enter-focus >/dev/null
ENTER_MARK=$(tk_marker tk-enter-focus)
tk_tree; tk_key home
for i in $(seq 1 "${IA:-0}"); do tk_key down; done
tk_key enter; sleep 3
dump tk-enter >/dev/null; shot tk-enter
ENTER_DOC=$(doc_line tk-enter)
ENTER_NAME=$(tree_has tk-enter a.py)
ENTER_TREE_AFTER=$(tree_order tk-enter | tr '\n' ' ')
f03_tree_enter_ok() { # $1 the editor's own first line, $2 a node carrying the file's name after the open
  [ "$1" = "value = 1" ] || { echo 0; return; }
  [ "$2" = 1 ] || { echo 0; return; }
  echo 1
}
if [ "$ENTER_MARK" != 1 ]; then
  resn F03-TREE-KB-ENTER "Enter on the selected file row opens that file in the editor" \
    "the tree never took the keyboard: after Ctrl+Shift+E the sidebar header carried no focus marker (tk-enter-focus.xml), so Enter was never addressed to the tree"
else
  res F03-TREE-KB-ENTER "Enter on the selected row opens that row's file: a.py's row (index ${IA:-?}) was selected with HOME and ${IA:-?} DOWN(s), Enter put '${ENTER_DOC:-nothing}' in the editor, and a node carrying a.py is on the screen afterwards ($ENTER_NAME; the tree itself reads '${ENTER_TREE_AFTER% }', which is what the app's own close-on-open leaves on a phone-width screen)" \
    "$(f03_tree_enter_ok "$ENTER_DOC" "$ENTER_NAME")" \
    "tk-enter-focus.xml tk-enter.xml tk-enter.png"
fi

# ---------- F03-TREE-KB-EXPAND ----------
# "arrows/Enter expand and open": RIGHT on a folder row expands it, and the child row is the witness; LEFT on the same row
# collapses it and the child row goes. Enter on a folder row toggles it too (MainActivity.treeKey), which is why this row
# uses the arrows: the criterion names them.
tk_tree; dump tk-expand-focus >/dev/null; shot tk-expand-focus
EXP_MARK=$(tk_marker tk-expand-focus)
IS=$(tk_idx tk-expand-focus sub || true)
tk_tree; tk_key home
for i in $(seq 1 "${IS:-0}"); do tk_key down; done
tk_key right; sleep 3
dump tk-expand-open >/dev/null; shot tk-expand-open
# THE ORDER IS KEPT AS ROWS AND JOINED ONLY FOR THE CELL, BECAUSE THE JOIN IS WHAT BROKE THIS ROW. Run 50801711119 printed
# "rows after RIGHT 'sub c.py a.py b.py'" and "the child row present (0)" in one breath: the anchored count was run against
# the space-joined order, which has no line beginning with c.py, so the row reded a product that had published the child
# and would have done so on every build in every state. The count is now taken over the rows the app drew, before any
# join, and the joined count is kept beside it so the cell can print both numbers and the record shows which one measured.
EXP_ORDER_OPEN_ROWS=$(tree_order tk-expand-open)
EXP_ORDER_OPEN=$(printf '%s\n' "$EXP_ORDER_OPEN_ROWS" | tr '\n' ' ')
# THE CHILD IS A TREE ROW, NOT A NAME SOMEWHERE ON THE SCREEN. tree_has reads any node whose text is exactly c.py, and a
# tab carrying that name would satisfy it - the same hole the column test left in the order. The row reads the child out
# of the order the app itself drew, so a name elsewhere cannot stand in for a row.
EXP_OPEN=$(tk_rows_matching "$EXP_ORDER_OPEN_ROWS" c.py)
EXP_OPEN_JOINED=$(printf '%s\n' "$EXP_ORDER_OPEN" | grep -c '^c\.py$')
tk_key left; sleep 2
dump tk-expand-closed >/dev/null; shot tk-expand-closed
EXP_ORDER_CLOSED_ROWS=$(tree_order tk-expand-closed)
EXP_ORDER_CLOSED=$(printf '%s\n' "$EXP_ORDER_CLOSED_ROWS" | tr '\n' ' ')
EXP_CLOSED=$(tk_rows_matching "$EXP_ORDER_CLOSED_ROWS" c.py)
EXP_CLOSED_JOINED=$(printf '%s\n' "$EXP_ORDER_CLOSED" | grep -c '^c\.py$')
EXP_UNIQ=$(tk_unique tk-expand-open)
f03_tree_expand_ok() { # $1 the focus marker, $2 the child row after RIGHT, $3 the child row after LEFT, $4 1 when no fixture name appears twice in the order the drive was built from
  [ "$1" = 1 ] || { echo 0; return; }
  [ "$2" -ge 1 ] 2>/dev/null || { echo 0; return; }
  [ "$3" = 0 ] || { echo 0; return; }
  [ "$4" = 1 ] || { echo 0; return; }
  echo 1
}
if [ "$EXP_MARK" != 1 ]; then
  resn F03-TREE-KB-EXPAND "RIGHT expands the selected folder row and LEFT collapses it" \
    "the tree never took the keyboard: after Ctrl+Shift+E the sidebar header carried no focus marker (tk-expand-focus.xml), so RIGHT and LEFT were never addressed to the tree"
elif [ -z "$IS" ]; then
  # THE ROW BELOW PRESSES RIGHT AND LEFT ON THE ROW THAT HAS FOCUS, AND WHICH ROW THAT IS COMES FROM THIS READ. When
  # `tk_idx tk-expand-focus sub` gives nothing the index is 0, no Down is pressed, and the two keys land on whatever row
  # the tree happened to select - so the child row that follows is the product's answer to a key nobody aimed at it. The
  # cell would then say RIGHT does not expand the folder when the truth is that the folder row was never found.
  resn F03-TREE-KB-EXPAND "RIGHT expands the selected folder row and LEFT collapses it" 0 "not measured: 'tk_idx tk-expand-focus sub' returned nothing from tk-expand-focus.xml, so the sub folder row's index was never read and the RIGHT and LEFT below were pressed on whichever row the tree had selected"
else
  res F03-TREE-KB-EXPAND "RIGHT on the folder row (sub, index ${IS:-?}) publishes its child and LEFT takes it back: rows after RIGHT '${EXP_ORDER_OPEN% }' with the child row present ($EXP_OPEN rows named c.py in the order the app drew; the count over the space-joined order reads $EXP_OPEN_JOINED, which is this row's old defect and never a product state), rows after LEFT '${EXP_ORDER_CLOSED% }' with it gone ($EXP_CLOSED rows named c.py; joined order $EXP_CLOSED_JOINED); every name once in the order the drive used $EXP_UNIQ" \
    "$(f03_tree_expand_ok "$EXP_MARK" "$EXP_OPEN" "$EXP_CLOSED" "$EXP_UNIQ")" \
    "tk-expand-focus.xml tk-expand-open.xml tk-expand-open.png tk-expand-closed.xml tk-expand-closed.png"
fi

# ---------- F03-TREE-KB-HIDE ----------
# Ctrl+B again closes the tree, and the useful half of that is the keyboard coming back: the editor's own status line is
# the witness (End puts the caret at the end of a.py's nine-character line, Col 10, and Home puts it back at Col 1). A
# chord that hid the sidebar and left the keys nowhere would read as a tree that went away and an editor that ignored End.
tk_tree; dump tk-hide-before >/dev/null; shot tk-hide-before
HIDE_BEFORE=$(tree_order tk-hide-before | tr '\n' ' ')
ctrl b; sleep 2
dump tk-hide-after >/dev/null; shot tk-hide-after
HIDE_AFTER=$(tree_order tk-hide-after | tr '\n' ' ')
tk_key end; sleep 1; dump tk-hide-end >/dev/null
HIDE_END=$(status_of tk-hide-end)
tk_key home; sleep 1; dump tk-hide-home >/dev/null
HIDE_HOME=$(status_of tk-hide-home)
f03_tree_hide_ok() { # $1 rows before, $2 rows after, $3 the status line after End, $4 the status line after Home
  [ -n "$1" ] || { echo 0; return; }
  [ -z "$2" ] || { echo 0; return; }
  [ "$3" = "Ln 1, Col 10" ] || { echo 0; return; }
  [ "$4" = "Ln 1, Col 1" ] || { echo 0; return; }
  echo 1
}
res F03-TREE-KB-HIDE "Ctrl+B closes the tree and gives the keyboard back to the editor: the tree's rows were '${HIDE_BEFORE% }' before the chord and '${HIDE_AFTER% }' after it, and the editor's own status line then moved to '${HIDE_END:-nothing}' on End and '${HIDE_HOME:-nothing}' on Home, which a tree holding the keyboard could not do" \
  "$(f03_tree_hide_ok "$HIDE_BEFORE" "$HIDE_AFTER" "$HIDE_END" "$HIDE_HOME")" \
  "tk-hide-before.xml tk-hide-before.png tk-hide-after.xml tk-hide-after.png tk-hide-end.xml tk-hide-home.xml"

# ---------- F03-TREE-KB-CTL: the control the five verdicts above are read against =====
# Each verdict is fed the worlds it must refuse, so a green row above is a measurement and not a function that always
# answers 1: a tree that was already open before the chord, a chord that showed nothing, a DOWN that moved nothing, an UP
# that moved nothing, a row whose two files are the same, an Enter that opened another file, an Enter that opened no tab,
# a RIGHT that published nothing, a LEFT that left the child behind, and a chord that hid the tree but left the editor
# deaf to End.
# THE READER IS JUDGED ON THREE LITERAL SCREENS, because the defect the first run showed was in the reader and not in any
# verdict: a tab laid out under a floating sidebar, and a name that appears twice. The healthy screen is the fixture's own
# order below a header; the contaminated one puts two tabs at the header's own height, which is what a phone-width screen
# looks like, and the reader must not count them; the third holds a name twice and the uniqueness reader must refuse it.
printf '%s' '<node text="kp_saf_split  ◀" bounds="[0,0][400,90]"/><node text="sub" bounds="[0,90][400,150]"/><node text="a.py" bounds="[0,150][400,210]"/><node text="b.py" bounds="[0,210][400,270]"/>' > "$OUT/ctl-tree-healthy.xml"
printf '%s' '<node text="a.py" bounds="[0,0][200,80]"/><node text="b.py" bounds="[200,0][400,80]"/><node text="kp_saf_split  ◀" bounds="[0,0][400,90]"/><node text="sub" bounds="[0,90][400,150]"/><node text="a.py" bounds="[0,150][400,210]"/><node text="b.py" bounds="[0,210][400,270]"/>' > "$OUT/ctl-tree-tabs.xml"
printf '%s' '<node text="kp_saf_split  ◀" bounds="[0,0][400,90]"/><node text="a.py" bounds="[0,90][400,150]"/><node text="a.py" bounds="[0,150][400,210]"/>' > "$OUT/ctl-tree-dup.xml"
TK_HEALTHY=$(tree_order ctl-tree-healthy | tr '\n' ' ')
TK_TABS=$(tree_order ctl-tree-tabs | tr '\n' ' ')
TK_DUP=$(tk_unique ctl-tree-dup)
TK_CTL_OK=1
[ "$TK_HEALTHY" = "sub a.py b.py " ] || TK_CTL_OK=0
[ "$TK_TABS" = "sub a.py b.py " ] || TK_CTL_OK=0
[ "$TK_DUP" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_focus_ok 'a.py b.py sub' 0 1)" = 1 ] || TK_CTL_OK=0
[ "$(f03_tree_focus_ok 'a.py b.py sub' 1 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_focus_ok 'a.py b.py sub' 0 0)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_focus_ok '' 0 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_show_ok '' 'a.py b.py sub' 1)" = 1 ] || TK_CTL_OK=0
[ "$(f03_tree_show_ok 'a.py b.py' 'a.py b.py sub' 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_show_ok '' '' 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_show_ok '' 'a.py' 0)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_move_ok 1 'value = 1' 'value = 2' 'value = 1' 1 1)" = 1 ] || TK_CTL_OK=0
[ "$(f03_tree_move_ok 1 'value = 1' 'value = 1' 'value = 1' 1 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_move_ok 1 'value = 1' 'value = 2' 'value = 2' 1 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_move_ok 0 'value = 1' 'value = 2' 'value = 1' 1 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_move_ok 1 'value = 1' 'value = 2' 'value = 1' 0 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_move_ok 1 'value = 1' 'value = 2' 'value = 1' 1 0)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_enter_ok 'value = 1' 1)" = 1 ] || TK_CTL_OK=0
[ "$(f03_tree_enter_ok 'value = 2' 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_enter_ok 'value = 1' 0)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_enter_ok '' 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_expand_ok 1 1 0 1)" = 1 ] || TK_CTL_OK=0
[ "$(f03_tree_expand_ok 1 0 0 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_expand_ok 1 1 0 0)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_expand_ok 1 1 1 1)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_expand_ok 0 1 0 1)" = 0 ] || TK_CTL_OK=0
# THE COUNTER IS ITSELF A THING THAT CAN BE WRONG, SO IT IS FED WORLDS TOO. Every expand world above feeds the VERDICT a
# literal 1 or 0, so a counter that always answers 0 arrives at the verdict as "a RIGHT that published nothing" - a shape
# the control expects 0 for - and nothing distinguishes a product that published nothing from a counter that cannot see
# what it published. The two below are the order itself, with the child row in it and without: 1 and 0.
[ "$(tk_rows_matching 'sub
c.py
a.py
b.py' c.py)" = 1 ] || TK_CTL_OK=0
[ "$(tk_rows_matching 'sub
a.py
b.py' c.py)" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_hide_ok 'a.py b.py sub' '' 'Ln 1, Col 10' 'Ln 1, Col 1')" = 1 ] || TK_CTL_OK=0
[ "$(f03_tree_hide_ok 'a.py b.py sub' 'a.py' 'Ln 1, Col 10' 'Ln 1, Col 1')" = 0 ] || TK_CTL_OK=0
[ "$(f03_tree_hide_ok 'a.py b.py sub' '' 'Ln 1, Col 1' 'Ln 1, Col 1')" = 0 ] || TK_CTL_OK=0
res F03-TREE-KB-CTL "the six F03 tree verdicts refuse their failure shapes, and the tree's row counter finds a child row when one is there: a marker drawn with the keyboard still in the editor, a marker missing after the focus chord, a tree already open before the chord, a chord that showed nothing, a DOWN and an UP that moved nothing, a file that did not change, an Enter that opened another file, an Enter with no tab, a RIGHT that published nothing, a LEFT that left the child behind, a hide that left the editor deaf to End, an order with the child row in it counted 1 and the same order without it counted 0; and the three literal screens ctl-tree-healthy.xml, ctl-tree-tabs.xml and ctl-tree-dup.xml, which feed the tree reader and the uniqueness reader rather than any verdict" $TK_CTL_OK \
  "thirty-one literal worlds: focus (4), show (4), move (6), enter (4), expand (5) and the row counter (2) fed to the six verdict functions and to tk_rows_matching; and three screens written into this artifact and read by the tree reader itself - ctl-tree-healthy.xml is the fixture's own order below the header (the world the reader must read as 'sub a.py b.py'), ctl-tree-tabs.xml is the same rows with two tabs laid out at the header's own height (the world it must not count), and ctl-tree-dup.xml holds a name twice (the world tk_unique must refuse with 0)"

# ---------- F03-RESTART-WELCOME-DOOR and F03-RESTART-WELCOME-NEVER ----------
# HIS RULE, RECORDED (4 Dec 2026): Welcome shows on every launch unless "don't show again" has been saved, and once saved it
# stays away until Settings brings it back. So a restart that holds a project and has no open tabs is SUPPOSED to land on the
# Welcome page - clearWelcomeForTree sits inside `if (remember)` on purpose (MainActivity.kt:3938, :3959). The rule is the
# product. What the rule does not license is a project that is held and unreachable: on a phone the drawer is not composed
# under the page (MainActivity.kt:2177), so the tree is off screen until a door opens it. A door that does not open is the
# same bug wearing a rule's clothes, which is what these two rows measure, as a pair:
#   F03-RESTART-WELCOME-DOOR   page up after the restart, the tree's own rows NOT on screen, then ONE door (Ctrl+B, the app's
#                              own tree toggle, :3775) and the tree's rows ARE there under the header naming the folder.
#   F03-RESTART-WELCOME-NEVER  "don't show again" saved the way the palette command saves it, same restart: no page at all
#                              and the tree's rows there directly, with no door pressed. If this one fails, the rule is broken
#                              rather than being followed.
# NEITHER ROW IS REACHED WITH TABS OPEN. A restart that restores a file tab has no Welcome tab to show (MainActivity.kt:7788
# removes one when showWelcome is false, and startDoc only runs on a start with nothing to restore, :7025), so this state is
# the one every other restart row misses - KFLOW-GRANT restarts with a file tab open, which is exactly the case where the
# page cannot appear. The tabs are closed here and the closure is READ, not assumed: the cell carries the status line the
# close left behind, and a restart that brings a tab back is NO-SIGNAL naming it, because then the screen is not this row's.
welcome_nodes() { grep -o "Don.t show this again" "$OUT/$1.xml" 2>/dev/null | wc -l; }
restart_door_ok() { # welcome-nodes tree-rows-after-door sidebar-names-folder -> 1 only when the page was up AND the door opened
  [ "${1:-0}" -ge 1 ] 2>/dev/null || { echo 0; return; }
  case "${2:-}" in *a.py*) : ;; *) echo 0; return ;; esac
  [ "${3:-0}" = 1 ] || { echo 0; return; }
  echo 1
}
restart_never_ok() { # welcome-nodes tree-rows sidebar-names-folder -> 1 only when the page is GONE and the tree is there anyway
  [ "${1:-1}" -eq 0 ] 2>/dev/null || { echo 0; return; }
  case "${2:-}" in *a.py*) : ;; *) echo 0; return ;; esac
  [ "${3:-0}" = 1 ] || { echo 0; return; }
  echo 1
}
restart_now() { # force-stop and start, the way a kill does: HOME first so onPause writes the open list
  $ADB shell input keyevent 3; sleep 2
  $ADB shell am force-stop $PKG; sleep 1
  $ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 8
}
close_all_tabs() { local i; for i in 1 2 3 4 5 6; do ctrl w; done; }

close_all_tabs
dump restart-notabs >/dev/null
NOTABS_STATUS=$(status restart-notabs)
restart_now
dump restart-welcome >/dev/null; shot restart-welcome
WELCOME_R=$(welcome_nodes restart-welcome)
# THE PAGE IS ONLY THIS ROW'S STATE WHEN NO DOCUMENT CAME BACK. A restored tab is a fact about the open list, not about the
# page, and reading it as "the page was missing" would red a product that did the right thing on a screen this harness set
# up wrong. The reader is the status line, not a name: a tab row and a tree row both carry a.py, and only an editor in front
# carries 'Ln n, Col m'.
TREE_PRE=$(tree_order restart-welcome | tr '\n' ' ')
DOOR_NOTE=""
if [ -n "$TREE_PRE" ]; then
  TREE_POST="$TREE_PRE"
  SIDE_R=$(sidebar_has restart-welcome)
  DOOR_NOTE="; the tree was already on the screen beside the page at this window size, so no door was needed and none was pressed"
else
  ctrl b; sleep 2
  dump restart-door >/dev/null; shot restart-door
  TREE_POST=$(tree_order restart-door | tr '\n' ' ')
  SIDE_R=$(sidebar_has restart-door)
  DOOR_NOTE="; Ctrl+B (:3775) was pressed once and the tree's rows came from restart-door.xml"
fi
if [ "$WELCOME_R" -eq 0 ] && [ -n "$(status restart-welcome)" ]; then
  resn F03-RESTART-WELCOME-DOOR "after a restart that holds the project and has no open tabs, the Welcome page is up and the tree is one door away" 0 "a tab for a.py came back after the restart (restart-welcome.xml), so the screen is a restored document and not the launch state this row is about; the close before it read status '${NOTABS_STATUS:-nothing}', which is the reading that says the tabs were gone before the kill"
else
  res F03-RESTART-WELCOME-DOOR "after a restart that holds the project and has no open tabs, the Welcome page is up ('Don't show this again' nodes $WELCOME_R) and the project is one door away: the tree's own rows were '${TREE_PRE% }' before the door and '${TREE_POST% }' after it, under the header naming $FOLDER ($SIDE_R)$DOOR_NOTE. The close before the restart left status '${NOTABS_STATUS:-nothing}', and the open list is what onPause wrote when HOME was pressed" \
    "$(restart_door_ok "$WELCOME_R" "$TREE_POST" "$SIDE_R")" \
    "restart-notabs.xml restart-welcome.xml restart-welcome.png restart-door.xml restart-door.png"
fi

# The same state, with the rule's other half: "don't show again" saved by the palette command that writes it (gap_rows.sh:429
# reads the same pref from the same file), then the same restart, and the tree has to be there with no door pressed at all.
cshift p; sleep 1.2; txt "Settings: Show Welcome on launch (toggle)"; sleep 1
dump restart-never-pal >/dev/null; $ADB shell input keyevent 66; sleep 2
WSET_F=$( $ADB shell "run-as $PKG cat files/settings.json" 2>/dev/null | grep -c '"showWelcome": *false')
WSET_T=$( $ADB shell "run-as $PKG cat files/settings.json" 2>/dev/null | grep -c '"showWelcome": *true')
close_all_tabs
dump restart-never-notabs >/dev/null
NEVER_STATUS=$(status restart-never-notabs)
restart_now
dump restart-never >/dev/null; shot restart-never
WELCOME_N=$(welcome_nodes restart-never)
TREE_N=$(tree_order restart-never | tr '\n' ' ')
SIDE_N=$(sidebar_has restart-never)
if [ "${WSET_F:-0}" -lt 1 ]; then
  resn F03-RESTART-WELCOME-NEVER "with 'don't show again' saved, a restart holding the project shows the tree directly" 0 "the palette command did not save showWelcome=false (files/settings.json: showWelcome true $WSET_T, false $WSET_F), so this launch says nothing about the rule; restart-never-pal.xml holds the palette it was typed into"
else
  res F03-RESTART-WELCOME-NEVER "with 'don't show again' saved (files/settings.json says showWelcome=false $WSET_F), the same restart shows no Welcome page ('Don't show this again' nodes $WELCOME_N) and the project's own tree rows directly ('${TREE_N% }') under the header naming $FOLDER ($SIDE_N), with no door pressed. The close before the restart left status '${NEVER_STATUS:-nothing}'" \
    "$(restart_never_ok "$WELCOME_N" "$TREE_N" "$SIDE_N")" \
    "restart-never-pal.xml restart-never.xml restart-never.png"
fi

# THE CONTROL THE TWO VERDICTS ABOVE ARE READ AGAINST: literal worlds, not a product state. A page that was not up, a door
# that opened nothing, tree rows with no folder header, and a page still up after 'don't show again' all have to answer 0.
RC_OK=1
[ "$(restart_door_ok 1 'a.py b.py' 1)" = 1 ] || RC_OK=0
[ "$(restart_door_ok 0 'a.py b.py' 1)" = 0 ] || RC_OK=0
[ "$(restart_door_ok 1 '' 1)" = 0 ] || RC_OK=0
[ "$(restart_door_ok 1 'a.py b.py' 0)" = 0 ] || RC_OK=0
[ "$(restart_never_ok 0 'a.py b.py' 1)" = 1 ] || RC_OK=0
[ "$(restart_never_ok 1 'a.py b.py' 1)" = 0 ] || RC_OK=0
[ "$(restart_never_ok 0 '' 1)" = 0 ] || RC_OK=0
[ "$(restart_never_ok 0 'a.py b.py' 0)" = 0 ] || RC_OK=0
res F03-RESTART-CTL "the two restart verdicts refuse their failure shapes: a page that was not up, a door that opened no tree, tree rows with no header naming the folder, and a page still up after 'don't show again' each answer 0, while the two states the rows are about answer 1" $RC_OK \
  "eight literal worlds fed to restart_door_ok and restart_never_ok: (page up, rows, header) = 1 1 1 -> 1, 0 1 1 -> 0, 1 0 1 -> 0, 1 1 0 -> 0 for the door; (page gone, rows, header) = 0 1 1 -> 1, 1 1 1 -> 0, 0 0 1 -> 0, 0 1 0 -> 0 for the rule's other half"


kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
. "$(dirname "$0")/lib/exit_tail.inc.sh"
