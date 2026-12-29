# openfile(): the one way a row opens a document. picker -> USE THIS FOLDER -> ALLOW if present -> the file in the app's
# own sidebar. FILES ARE NOT SELECTABLE INSIDE AN OPEN_DOCUMENT_TREE PICKER: the tap is accepted, nothing is returned, no
# editor node appears, and the row then abstains saying "no editor node on screen" - the harness reporting its own mistake
# in the product's language (ART107). The order verified on the device (build 5fe207cc) is the picker, USE THIS FOLDER,
# ALLOW when the dialog appears, and only then the file. USE THIS FOLDER's bar sits at y 891-1017 and overlays the file
# rows, so the tap here is by node text and never a coordinate. The sidebar tap is then VERIFIED against the app's own
# file.open line rather than assumed from having sent it: a tap the app did not receive as a file row's click returns 1
# with OPENFILE_WHY saying which assertion failed, so the caller abstains in its own words instead of reporting the
# product as unable to open a file it was never asked to open.
#
# This lived as an inline copy in ten scripts, which is how a defect in one place stayed in ten. The caller supplies
# the row emitter; OPENFILE_RECORD_TREE=1 additionally records DOPEN (the app's own
# "welcome.close reason=tree" line), which is a row only a script that registered that id may write.
# THE READER THIS FILE NEEDS IS HERE, NOT IN THE CALLER. openfile() tapped its way through the picker with a reader that
# some drivers define and no library does - so a driver that sourced this file without also defining it died at the first
# tap with "command not found", returned 1, and its cells abstained two steps later saying the product would not open a
# file. The box measured exactly that on lsp_refs_rows.sh: four cells, four abstentions, and the only trace was that line
# on stderr. A library that requires the caller to define a function is a library with a hidden contract, and the failure
# is silent at the call site.
#
# The dump comes from lib/dump.inc.sh, the row window from lib/row_window.inc.sh, and the reader from
# lib/text_attrs_reader.inc.sh - the node reader on its own, with
# no row writers in it. Not lib/text_attrs.inc.sh, which has the same reader and also calls res() and resn():
# lib_closure_check refused that ("diff_frames.sh sources lib/text_attrs.inc.sh, which calls resn(), and resn() is defined
# nowhere in that driver's closure"), and a private copy of the parse here was refused by window_lint, because
# `<node [^>]*>` ends at the first '>' and a node's text can hold one. The reader was split into its own file so both
# checkers are satisfied by one shared implementation.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/dump.inc.sh"
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/text_attrs_reader.inc.sh"
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/logcount.inc.sh"   # count_read(): a capture that can say it was not read
# ROW_WINDOW_CLOSE IS THE SAME KIND OF DEPENDENCY AND WAS THE ONE NOBODY SOURCED. The DOPEN branch below calls it, and
# three of this file's callers never source row_window.inc.sh - completion_ime_rows.sh, files_tree_arrives_rows.sh and
# lsp_highlight_rows.sh - so on those the one path that writes a row instead of abstaining called a function that was not
# there. res() is NOT sourced here and must not be: the caller supplies the row emitter, which the header above states and
# which ready.inc.sh:13-16 and row_cells.inc.sh:83-85 keep for the same reason. A dependency this file calls itself is
# this file's to source; an emitter the caller owns is not.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/row_window.inc.sh"   # row_window_close(): the DOPEN branch's row window
_openfile_xy() { # dumpname ERE -> "x y" on stdout, 1 when the dump could not be read or nothing matched
  local tag=$1 pat=$2
  dump_to "$tag" || return 1
  text_attrs_center "$OUT/$tag.xml" "$pat"
}

# THE TWO COUNTS THAT VERIFY THE TAP ARE READ, AND THE READ IS PROVEN. They came from `adb logcat -d ... 2>/dev/null | grep -c`,
# which cannot tell "the app logged nothing" from "logcat never answered": both give 0, so a logcat that failed left after equal
# to before and the row blamed the tap for a document that may well have opened. The capture keeps adb's status, and a capture
# that did not happen is a NO-SIGNAL naming it rather than a count of zero. An empty log is a reading of zero and says so with
# --empty-is-zero, so the log holds nothing the product did not write.
_openfile_logcount() { # <pattern> ; sets LC_N and LC_WHY; 1 when the log was not read or the count could not be taken
  local pat=$1 lc="${OUT:-${TMPDIR:-/tmp}}/openfile-logcat.txt"
  LC_N=0; LC_WHY=""
  if ! adb logcat -d -s KeyPort > "$lc" 2>/dev/null; then
    LC_WHY="adb logcat exited non-zero, so the app log was not read"
    return 1
  fi
  count_read --empty-is-zero "$lc" "$pat"
}

_openfile_last_return() { # the app's last granted-path line, verbatim; empty when it logged none
  adb logcat -d -s KeyPort 2>/dev/null | grep 'folder.picker return result=path:' | tail -1
}

# openfile_read_back FOLDER SINCE -> 0 only when the app logged a NEW result=path: line ending in /FOLDER.
#
# THE READ-BACK MOVED HERE FROM lib/saf_folder.inc.sh, AND IT REPLACES A WEAKER ONE IN THIS FILE. The check openfile() used
# to run inline counted the app's return lines with `adb logcat -d ... | grep -c`, which cannot tell "the app logged
# nothing" from "logcat never answered": both are 0, and a logcat that failed made a returned tree read as a picker that
# never answered. The folder side had already solved that with count_read --empty-is-zero (logcount.inc.sh) and proved it
# with a refusing case; the file side was still counting the old way. One act, one verification: this is it, and openfile()
# calls it instead of its own copy.
#
# SINCE is the number of result=path: lines taken BEFORE the tap, so an open earlier in the same run cannot answer for
# this one. Sets OPENFILE_RET (the app's line, verbatim) and OPENFILE_WHY (which step failed, or the path that came back
# instead of the one this grant needed).
openfile_read_back() { # FOLDER SINCE
  local folder=${1:-} since=${2:-0} i ret
  OPENFILE_RET=""; OPENFILE_WHY=""
  if [ -z "$folder" ]; then OPENFILE_WHY="no folder was named, so there was no path to check the picker's answer against"; return 1; fi
  for i in $(seq 1 10); do
    if ! _openfile_logcount 'folder.picker return result=path:'; then
      OPENFILE_WHY="the app log could not be read ($LC_WHY), so whether the picker returned a tree was not measured"
      return 1
    fi
    if [ "$LC_N" -gt "${since:-0}" ]; then
      ret=$(_openfile_last_return)
      OPENFILE_RET="$ret"
      # THE PATH IS THE ANSWER. A picker that returned a tree has said WHICH tree, and the only question left is whether it
      # is the one this grant needed. SABOTAGE accepts any path so the selftests can show this comparison is the refusal;
      # both names are honoured because the folder-side selftest still sets the older one.
      if [ "${OPENFILE_READ_BACK_SABOTAGE:-${SAF_FOLDER_SABOTAGE:-0}}" = 1 ]; then return 0; fi
      case "$ret" in
        *"/$folder") return 0 ;;
        *) OPENFILE_WHY="the picker returned a tree, but not the one this grant needs: the app logged '$ret' and the grant needs a path ending in /$folder"
           return 1 ;;
      esac
    fi
    sleep 1
  done
  if _openfile_logcount 'folder.picker return result=cancel' && [ "$LC_N" -gt 0 ]; then
    OPENFILE_WHY="the picker returned no tree ('folder.picker return result=cancel'): USE THIS FOLDER was not the control that finished it, so no folder was granted"
  else
    OPENFILE_WHY="USE THIS FOLDER was tapped but the app logged no new 'folder.picker return result=path:' within 10s, so the result never reached it"
  fi
  return 1
}

openfile() { # $1 = file name pattern, $2 = the folder the project must be (default kpproj)
  local f="$1" folder="${2:-kpproj}" i xy xy2 name before after hit tries ret now
  OPENFILE_WHY=""   # the caller prints this when the function returns 1: which assertion failed, in the row's own words
  OPENFILE_PID_NOTE=""   # set when the app's process changed under this open, and appended to whatever the row says
  # THE PROCESS IS PART OF THE SCREEN'S IDENTITY, AND THE BOX FOUND THE CASE THAT PROVES IT: a leg whose app was pid 7985
  # at the first open and 8558 at the second tapped a box derived from a dump of a process that no longer existed. Two
  # dumps a second apart can agree about a screen that belongs to a process which is gone, which is why the settle test
  # below cannot catch a restart by itself. So the pid is marked here and read again immediately before every tap.
  PID0=$(adb shell pidof "${PKG:-app.keyport.ide}" 2>/dev/null | tr -d '\r')
  . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/keycodes.inc.sh"   # K[]: the key is named, never its number
  # THE PICKER HAS TO BE PROVEN ON SCREEN BEFORE ANY OF ITS STEPS MEAN ANYTHING. The app takes one folder picker at a time
  # and refuses a second with its own line (MainActivity.kt:1736-1739, "folder.picker ignored, one is already open"), so a
  # chord sent while a previous picker is still up is a no-op. Every tap below then finds nothing, its own guard skips it,
  # and the function walks on to the sidebar and taps a file in a screen that is not the project: an open that never
  # started, reported downstream as the product refusing a file. That is the second-open shape - the first open of a
  # session works and a later one does not, with no error anywhere.
  # CTRL_LEFT 113 and SHIFT_LEFT 59 are the modifiers; the final key is Ctrl+Shift+O, the folder picker.
  local returns0
  returns0=$(adb logcat -d -s KeyPort 2>/dev/null | grep -c 'folder.picker return result=path:')
  # THE PICKER'S REMEMBERED FOLDER IS NOT THIS ROW'S, IN EITHER DIRECTION. A picker that reopens where the last script
  # left it grants THAT folder when USE THIS FOLDER is tapped, and a picker with nothing remembered opens at Recent where
  # the fixture folder is not on screen at all. Both were measured on the device: 4854dd38 returned Documents/KpFlow (the
  # terminal leg's folder) and the same leg after `pm clear com.google.android.documentsui` returned nothing, because the
  # kpproj row was never there to tap and USE THIS FOLDER granted a disabled selection. So the state is cleared here, and
  # the folder is navigated to and proved below rather than inherited and hoped for.
  adb shell pm clear com.google.android.documentsui >/dev/null 2>&1 || true
  adb shell input keycombination 113 59 "${K[o]}"
  local up=0 t
  for t in $(seq 1 10); do
    sleep 1
    adb shell uiautomator dump /sdcard/openfile.xml >/dev/null 2>&1
    adb exec-out cat /sdcard/openfile.xml > "$OUT/openfile-picker.xml" 2>/dev/null
    grep -q 'package="com.google.android.documentsui"' "$OUT/openfile-picker.xml" 2>/dev/null && { up=1; break; }
  done
  if [ "$up" != 1 ]; then
    if adb logcat -d -s KeyPort 2>/dev/null | grep -q 'folder.picker ignored, one is already open'; then
      OPENFILE_WHY="the app refused a second folder picker ('folder.picker ignored, one is already open', MainActivity.kt:1737), so a previous picker was never dismissed and this open never started"
    elif adb logcat -d -s KeyPort 2>/dev/null | grep -q 'folder.picker launched'; then
      OPENFILE_WHY="the app launched the folder picker ('folder.picker launched') but no picker window was on screen after 10s (openfile-picker.xml)"
    else
      OPENFILE_WHY="the Ctrl+Shift+O chord reached no picker and the app logged no 'folder.picker launched' (openfile-picker.xml, logcat -s KeyPort)"
    fi
    return 1
  fi
  # A PICKER THAT CANNOT GRANT WHERE IT LANDED IS NOT A PICKER THAT LACKS THE FOLDER. The device box's run showed the
  # restriction dialog ("Can't use this folder", with CREATE NEW FOLDER offered where USE THIS FOLDER should be) and no
  # kpproj row anywhere, and the sentence below then said the folder row was missing - naming the wrong cause for nine
  # rows. The dialog is read here, before any tap, so the row says what the screen said.
  if [ "${SABOTAGE_OPENFILE_RESTRICTED:-0}" != 1 ] && grep -q "Can't use this folder" "$OUT/openfile-picker.xml" 2>/dev/null; then
    OPENFILE_WHY="the picker opened on a location it cannot grant ('Can't use this folder', offering CREATE NEW FOLDER where USE THIS FOLDER belongs), so no folder row was reachable: nothing was opened and the app refused nothing"
    return 1
  fi
  # NAVIGATE FROM A KNOWN ROOT, THEN REQUIRE THE FOLDER. The tap this replaces was `&& [ -n "$xy" ] && { tap; }`, which
  # skipped silently when the row was not on screen: the picker then had nothing selected, USE THIS FOLDER was disabled,
  # and the open returned nothing with no line anywhere saying the folder was never reached.
  # A FOLDER THAT DOES NOT EXIST AND A FOLDER WITH NO MATCHING ROW ARE TWO DIFFERENT ANSWERS. "carries no '$folder' row"
  # sent the reader looking at the picker when the truth was that nothing had created the folder: eight row scripts
  # create /sdcard/Documents/kpproj themselves and the r11a pair did not, so its picker entered Documents, found it
  # empty, and the open was reported as a product refusal. The distinction costs one ls and names the real cause.
  if ! adb shell "test -d /sdcard/Documents/$folder" >/dev/null 2>&1; then
    OPENFILE_WHY="the folder this open needs does not exist on the device (/sdcard/Documents/$folder), so the picker had nothing to offer: no script created it before this open"
    return 1
  fi
  xy=$(_openfile_xy "oopen1a$RANDOM" '^Documents$') && [ -n "$xy" ] && { adb shell input tap $xy; sleep 2; }
  hit=0; last=""
  for tries in 1 2 3; do
    last="oopen1b$RANDOM"
    xy=$(_openfile_xy "$last" "^ *$folder\$") || xy=""
    [ -n "$xy" ] && { hit=1; break; }
    sleep 1
  done
  if [ "$hit" != 1 ]; then
    # THE CELL NAMES THE FILE THE RUN WROTE. The message said "(oopen1b dump)" while the dump on disk is oopen1b<random>.xml,
    # so a reader who went looking for it found nothing - the same shape as a row citing a name it never wrote. The last
    # attempt's name is carried into the sentence instead, so the citation resolves.
    OPENFILE_WHY="the picker is on screen but carries no '$folder' row after tapping Documents (dump: $last.xml), so the folder this open needs was never reached and USE THIS FOLDER would have granted whatever was already selected"
    return 1
  fi
  adb shell input tap $xy; sleep 2
  xy=$(_openfile_xy "oopen2$RANDOM" 'USE THIS FOLDER|Use this folder') || xy=""
  if [ -z "$xy" ]; then
    OPENFILE_WHY="the picker is on screen but offers no USE THIS FOLDER (oopen2 dump), so no folder could be chosen"
    return 1
  fi
  now=$(adb shell pidof "${PKG:-app.keyport.ide}" 2>/dev/null | tr -d '\r')
  if [ -n "$PID0" ] && [ -n "$now" ] && [ "$now" != "$PID0" ]; then
    OPENFILE_WHY="the app's process changed during the picker steps (pid $PID0 -> $now), so the picker screen this open was driving belonged to a process that no longer exists"
    return 1
  fi
  adb shell input tap $xy; sleep 3
  xy=$(_openfile_xy "oopen3$RANDOM" '^ALLOW$|^Allow$') && [ -n "$xy" ] && { adb shell input tap $xy; sleep 3; }
  # THE APP'S OWN LINE THAT SAYS THE PICKER CAME BACK WITH A TREE, read as an increase over the count taken before the chord
  # so a previous open in the same run cannot answer for this one. result=cancel is a different fact from a picker that
  # never opened, and both are the harness's.
  # THE VERIFICATION IS THE FOLDER SIDE'S, ONCE. openfile_read_back counts the app's return lines through count_read
  # --empty-is-zero, so a logcat that never answered is a NO-SIGNAL naming it rather than a count of zero that reads as a
  # picker that never returned a tree; and it requires the path the app logged to end in /$folder, which is the difference
  # between "the picker came back" and "it came back with the folder this row needed".
  if ! openfile_read_back "$folder" "${returns0:-0}"; then
    OPENFILE_WHY="$OPENFILE_WHY"
    return 1
  fi
  ret="$OPENFILE_RET"
  if [ "${OPENFILE_RECORD_TREE:-0}" = 1 ] && [ "${DOPEN_WRITTEN:-0}" != 1 ]; then
    DOPEN_WRITTEN=1
    if adb logcat -d -s KeyPort 2>/dev/null | grep -q 'welcome.close reason=tree'; then
      res DOPEN "tree received" 1 "the app logged welcome.close reason=tree after USE THIS FOLDER and ALLOW"
    else
      echo "| DOPEN | tree received | NO-SIGNAL | no welcome.close reason=tree in the app log - the picker never returned a tree, so no file can be opened |" >> "$OUT/results.md"; row_window_close
      echo "DOPEN NO-SIGNAL"
    fi
  fi
  OPENDUMP="oopen3${OPENDUMP_SUFFIX:-}"   # the picker screen's last dump, named by the caller's failure text
  # THE TAP HAS TO BE ONE THE APP RECEIVES AS A FILE ROW'S CLICK, AND THE ONLY WITNESS FOR THAT IS THE APP'S OWN LINE.
  # openUri's first act is Log.i("KeyPort", "file.open name=<name>") (MainActivity.kt:7362), written before any guard and
  # before the async read. A tap that reaches a row's clickable writes it; a tap that lands on a folder row (ws.toggle), on
  # nothing, or on a box the list has moved out from under writes nothing at all. That is the shape the device found: a row
  # that tapped a name, reported "no editor node on screen", and had no file.open line for that file anywhere in the run.
  #
  # TWO THINGS IN THE APP MOVE THE ROWS UNDER A CACHED COORDINATE, both in the sidebar. Every row tap sets ws.selected, and a
  # LaunchedEffect on it calls animateScrollToItem(selected-3) (MainActivity.kt:2697), so each tap starts a scroll; and
  # expanding a folder changes the length of ws.rows (:2704 -> activateTree -> ws.toggle). So the box is derived twice, a
  # second apart, and used only when the two dumps agree: that is the row's own text read in two settled screens, not a
  # number carried over from before something moved.
  name=${f//\\/}   # the app logs the file's own name, so the pattern's escapes come off
  for i in 1 2 3 4 5 6; do
    xy=$(_openfile_xy "oopen4a$RANDOM" "^ *$f\$") || xy=""
    if [ -z "$xy" ]; then
      OPENFILE_WHY="the sidebar carries no row whose own text is '$name' (oopen4a dump), so there was nothing to tap"
      sleep 2; continue
    fi
    sleep 1
    xy2=$(_openfile_xy "oopen4b$RANDOM" "^ *$f\$") || { sleep 2; continue; }
    if [ "$xy" != "$xy2" ]; then
      OPENFILE_WHY="the row for '$name' was still moving between two dumps a second apart ($xy then $xy2) - the sidebar animates on every selection change (MainActivity.kt:2697) - so no tap was sent on a box the list had left"
      continue
    fi
    now=$(adb shell pidof "${PKG:-app.keyport.ide}" 2>/dev/null | tr -d '\r')
    if [ -n "$PID0" ] && [ -n "$now" ] && [ "$now" != "$PID0" ]; then
      OPENFILE_PID_NOTE="the app's process changed under this open (pid $PID0 -> $now), so the box $xy came from a dump of a process that no longer exists; the row was re-derived on the new one"
      PID0="$now"
      continue
    fi
    if ! _openfile_logcount "file.open name=$name"; then
      OPENFILE_WHY="the app log could not be read before the tap ($LC_WHY), so there was no count to compare the tap against; no tap was sent"
      sleep 2; continue
    fi
    before=$LC_N
    adb shell input tap $xy; sleep 2
    if ! _openfile_logcount "file.open name=$name"; then
      OPENFILE_WHY="the app log could not be read after the tap ($LC_WHY), so whether the click opened a document was not measured; the tap was sent at $xy"
      sleep 1; continue
    fi
    after=$LC_N
    if [ "$after" -gt "$before" ]; then OPENDUMP="oopen4b${OPENDUMP_SUFFIX:-}"; return 0; fi
    OPENFILE_WHY="the tap at $xy reached the screen but the app logged no 'file.open name=$name' (count before $before, after $after), so the click did not reach a file row and no document was opened"
    sleep 1
  done
  OPENDUMP="oopen4b${OPENDUMP_SUFFIX:-}"
  [ -n "${OPENFILE_PID_NOTE:-}" ] && OPENFILE_WHY="$OPENFILE_WHY; $OPENFILE_PID_NOTE"
  return 1; }
