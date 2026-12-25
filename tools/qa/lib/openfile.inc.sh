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
# tap_text(), cshift() and the row emitter; OPENFILE_RECORD_TREE=1 additionally records DOPEN (the app's own
# "welcome.close reason=tree" line), which is a row only a script that registered that id may write.
openfile() { # $1 = file name pattern
  local f="$1" i xy xy2 name before after
  OPENFILE_WHY=""   # the caller prints this when the function returns 1: which assertion failed, in the row's own words
  . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/keycodes.inc.sh"   # K[]: the key is named, never its number
  # CTRL_LEFT 113 and SHIFT_LEFT 59 are the modifiers; the final key is Ctrl+Shift+O, the folder picker.
  adb shell input keycombination 113 59 "${K[o]}"; sleep 4
  xy=$(tap_text "oopen1$RANDOM" '^kpproj$') && [ -n "$xy" ] && { adb shell input tap $xy; sleep 2; }
  xy=$(tap_text "oopen2$RANDOM" 'USE THIS FOLDER|Use this folder'); [ -n "$xy" ] && { adb shell input tap $xy; sleep 3; }
  xy=$(tap_text "oopen3$RANDOM" '^ALLOW$|^Allow$'); [ -n "$xy" ] && { adb shell input tap $xy; sleep 3; }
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
    xy=$(tap_text "oopen4a$RANDOM" "^ *$f\$") || xy=""
    if [ -z "$xy" ]; then
      OPENFILE_WHY="the sidebar carries no row whose own text is '$name' (oopen4a dump), so there was nothing to tap"
      sleep 2; continue
    fi
    sleep 1
    xy2=$(tap_text "oopen4b$RANDOM" "^ *$f\$") || { sleep 2; continue; }
    if [ "$xy" != "$xy2" ]; then
      OPENFILE_WHY="the row for '$name' was still moving between two dumps a second apart ($xy then $xy2) - the sidebar animates on every selection change (MainActivity.kt:2697) - so no tap was sent on a box the list had left"
      continue
    fi
    before=$(adb logcat -d -s KeyPort 2>/dev/null | grep -c "file.open name=$name")
    adb shell input tap $xy; sleep 2
    after=$(adb logcat -d -s KeyPort 2>/dev/null | grep -c "file.open name=$name")
    if [ "${after:-0}" -gt "${before:-0}" ]; then OPENDUMP="oopen4b${OPENDUMP_SUFFIX:-}"; return 0; fi
    OPENFILE_WHY="the tap at $xy reached the screen but the app logged no 'file.open name=$name' (count before $before, after $after), so the click did not reach a file row and no document was opened"
    sleep 1
  done
  OPENDUMP="oopen4b${OPENDUMP_SUFFIX:-}"
  return 1; }
