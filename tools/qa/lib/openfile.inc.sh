# openfile(): the one way a row opens a document. picker -> USE THIS FOLDER -> ALLOW if present -> the file in the app's
# own sidebar. FILES ARE NOT SELECTABLE INSIDE AN OPEN_DOCUMENT_TREE PICKER: the tap is accepted, nothing is returned, no
# editor node appears, and the row then abstains saying "no editor node on screen" - the harness reporting its own mistake
# in the product's language (ART107). The order verified on the device (build 5fe207cc) is the picker, USE THIS FOLDER,
# ALLOW when the dialog appears, and only then the file. USE THIS FOLDER's bar sits at y 891-1017 and overlays the file
# rows, so the tap here is by node text and never a coordinate.
#
# This lived as an inline copy in ten scripts, which is how a defect in one place stayed in ten. The caller supplies
# tap_text(), cshift() and the row emitter; OPENFILE_RECORD_TREE=1 additionally records DOPEN (the app's own
# "welcome.close reason=tree" line), which is a row only a script that registered that id may write.
openfile() { # $1 = file name pattern
  local f="$1" i xy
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
  for i in 1 2 3 4 5 6; do
    OPENDUMP="oopen4${OPENDUMP_SUFFIX:-}"
    xy=$(tap_text "oopen4$RANDOM" "^ *$f\$") && [ -n "$xy" ] && { adb shell input tap $xy; sleep 2; return 0; }
    sleep 1
  done
  return 1; }
