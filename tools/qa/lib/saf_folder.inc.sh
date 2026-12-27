# saf_folder.inc.sh - granting a FOLDER in the SAF tree picker, and reading back the path the app says it got.
#
# WHY THIS EXISTS. Every folder-granting script in this tree tapped its way through the picker and then assumed the tap
# had landed: tap Documents, tap the folder row, tap USE THIS FOLDER, tap ALLOW, and go on to judge the screen. The picker
# never failed. On 2026-12-26 the device log shows three attempts in a row, each one returning a tree:
#
#   folder.picker launched initial=null
#   folder.picker return result=path:primary:Download/kp_saf_split
#
# and the app opened kp_saf_split while the script believed it had granted primary:Documents/kpproj, so every row below
# measured an empty editor. THE PICKER'S RETURN IS A READABLE ANSWER, so the grant does not have to be guessed: the app
# logs the path it granted, and a script that reads it can tell "the folder I wanted" from "some folder". That is the whole
# of this file.
#
# THE CONTRACT IS lib/openfile.inc.sh's, ON PURPOSE, AND THIS FILE DOES NOT INVENT A SECOND ONE. openfile() has verified
# this exact act for files since it was written: it clears the picker's remembered state (openfile.inc.sh:76), counts the
# app's own 'folder.picker return result=path:' lines before the chord and requires an increase afterwards (:69, :128), and
# requires the returned path to end in /<folder> (:143-147) with OPENFILE_WHY quoting the path that did come back. The
# folder-side scripts did none of those three things, which is how one act ended up with two verifications and only one of
# them could fail. The primitives are the same too - dump_to, text_attrs_center, count_read - so a reader who has read one
# file has read both.
#
# CONTRACT
#   saf_open_folder FOLDER [TAG]
#       Grants FOLDER through the SAF picker and proves it: 0 only when the app logged a NEW result=path: line ending in
#       /FOLDER. 1 with SAF_WHY naming which step failed and, when the picker answered, the path it actually returned.
#       Sets SAF_RET (the app's line, verbatim), SAF_PICKER (1 when the picker was proven on screen), SAF_TRIES.
#       The picker's remembered folder is cleared first, because a picker that reopens where the last script left it grants
#       THAT folder - measured on the device as kp_saf_split, a folder a manual sequence left in Download.
#       SAF_KEEP_PICKER=1 skips the clear, for a caller that is driving a picker it just opened itself.
#   saf_read_back FOLDER SINCE
#       The read-back on its own, for a caller that taps USE THIS FOLDER with its own evidence capture: 0 when a result
#       line newer than SINCE appeared and ends in /FOLDER; 1 with SAF_WHY naming the path that did come back, the cancel
#       line, or the absence of any line. SINCE is a count of result=path: lines taken BEFORE the tap, so an open earlier
#       in the same run cannot answer for this one.
#
# A SABOTAGE SWITCH, because a guard that cannot fail in the other direction is invisible: SAF_FOLDER_SABOTAGE=1 makes the
# path comparison accept any returned path. saf_folder_selftest.sh runs the refusing case with it set and requires that case
# to go red, so the check is shown to be what refuses, not the fixture.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/dump.inc.sh"
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/text_attrs_reader.inc.sh"
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/logcount.inc.sh"   # count_read(): a capture that can say it was not read
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/keycodes.inc.sh"   # K[o]: the chord's own key, named rather than numbered

_saf_xy() { # dumpname ERE -> "x y" on stdout, 1 when the dump could not be read or nothing matched
  local tag=$1 pat=$2
  dump_to "$tag" || return 1
  text_attrs_center "$OUT/$tag.xml" "$pat"
}

# THE COUNT THAT VERIFIES THE RETURN IS READ, AND THE READ IS PROVEN. `adb logcat -d ... | grep -c` cannot tell "the app
# logged nothing" from "logcat never answered": both give 0, and a logcat that failed would make a returned tree look like
# a picker that never answered. The capture keeps adb's status, and a capture that did not happen is a NO-SIGNAL naming it
# rather than a count of zero. An empty log is a reading of zero and says so with --empty-is-zero.
_saf_logcount() { # <pattern> ; sets LC_N and LC_WHY; 1 when the log was not read or the count could not be taken
  local pat=$1 lc="${OUT:-${TMPDIR:-/tmp}}/saf-folder-logcat.txt"
  LC_N=0; LC_WHY=""
  if ! adb logcat -d -s KeyPort > "$lc" 2>/dev/null; then
    LC_WHY="adb logcat exited non-zero, so the app log was not read"
    return 1
  fi
  count_read --empty-is-zero "$lc" "$pat"
}

_saf_last_return() { # the app's last granted-path line, verbatim; empty when it logged none
  adb logcat -d -s KeyPort 2>/dev/null | grep 'folder.picker return result=path:' | tail -1
}

# THE BAR SITS ON TOP OF THE LIST, AND A ROW UNDER IT CANNOT BE TAPPED. Measured on emulator-5554 on 2026-12-26:
# `USE THIS FOLDER` is [37,891][2363,1017] and the `Download` row is [188,977][352,1028] - entirely under the bar - while
# `Documents` is [2023,828][2210,879] and clear of it. A tap on a row under the bar lands on the bar, which grants
# whatever the picker is already standing in: that is how a run can grant kp_saf_split without ever tapping a row for it.
# The bar's own top comes from the dump, never from a constant, because the bar's height is the image's.
saf_bar_top() { # xml -> the top y of the USE THIS FOLDER bar on stdout; 1 when this screen shows no bar
  local b
  b=$(text_attrs_box "$1" 'USE THIS FOLDER|Use this folder') || return 1
  printf '%s' "$b" | awk '{print $2}'
}

saf_row_tap() { # dumpname ERE [tries] -> 0 when a tap ABOVE the bar was sent; sets SAF_TAPWHY when it was not
  local tag=$1 pat=$2 tries=${3:-4} i xy bar y
  SAF_TAPWHY=""
  for i in $(seq 1 "$tries"); do
    if ! dump_to "$tag"; then
      SAF_TAPWHY="the screen could not be dumped ($(dump_reason)), so no tap was sent"
      return 1
    fi
    if ! xy=$(text_attrs_center "$OUT/$tag.xml" "$pat"); then
      SAF_TAPWHY="no node on this screen matches $pat ($tag.xml), so there was nothing to tap"
      return 1
    fi
    bar=$(saf_bar_top "$OUT/$tag.xml") || bar=""
    y=${xy#* }
    if [ -n "$bar" ] && [ "$y" -ge "$bar" ]; then
      SAF_TAPWHY="the row for $pat is under the USE THIS FOLDER bar (row centre y $y, bar top $bar), so a tap there lands on the bar and grants the folder the picker is already standing in; the list was scrolled and re-read"
      adb shell input swipe "${xy%% *}" "$((bar - 60))" "${xy%% *}" "$((bar - 500))" 300
      sleep 1
      continue
    fi
    adb shell input tap $xy; sleep 1.5
    SAF_TAPWHY=""
    return 0
  done
  return 1
}

saf_read_back() { # FOLDER SINCE -> 0 when a new result=path: ending in /FOLDER appeared; sets SAF_RET, SAF_WHY
  local folder=${1:-} since=${2:-0} i ret
  SAF_RET=""; SAF_WHY=""
  if [ -z "$folder" ]; then SAF_WHY="no folder was named, so there was no path to check the picker's answer against"; return 1; fi
  for i in $(seq 1 10); do
    if ! _saf_logcount 'folder.picker return result=path:'; then
      SAF_WHY="the app log could not be read ($LC_WHY), so whether the picker returned a tree was not measured"
      return 1
    fi
    if [ "$LC_N" -gt "${since:-0}" ]; then
      ret=$(_saf_last_return)
      SAF_RET="$ret"
      # THE PATH IS THE ANSWER. A picker that returned a tree has said WHICH tree, and the only question left is whether
      # it is the one this grant needed. SABOTAGE accepts any path so the selftest can show this comparison is the refusal.
      if [ "${SAF_FOLDER_SABOTAGE:-0}" = 1 ]; then return 0; fi
      case "$ret" in
        *"/$folder") return 0 ;;
        *) SAF_WHY="the picker returned a tree, but not the one this grant needs: the app logged '$ret' and the grant needs a path ending in /$folder"
           return 1 ;;
      esac
    fi
    sleep 1
  done
  if _saf_logcount 'folder.picker return result=cancel' && [ "$LC_N" -gt 0 ]; then
    SAF_WHY="the picker returned no tree ('folder.picker return result=cancel'): USE THIS FOLDER was not the control that finished it, so no folder was granted"
  else
    SAF_WHY="USE THIS FOLDER was tapped but the app logged no new 'folder.picker return result=path:' within 10s, so the result never reached it"
  fi
  return 1
}

saf_open_folder() { # FOLDER [TAG] -> 0 when the app logged a new result=path: ending in /FOLDER
  local folder=${1:-} tag=${2:-safpick} i xy returns0
  SAF_WHY=""; SAF_RET=""; SAF_PICKER=0; SAF_TRIES=0
  if [ -z "$folder" ]; then SAF_WHY="no folder was named, so there was nothing to grant"; return 1; fi
  returns0=0
  if _saf_logcount 'folder.picker return result=path:'; then returns0=$LC_N; fi
  # THE PICKER'S REMEMBERED FOLDER IS NOT THIS CALL'S. A picker that reopens where the last script left it grants THAT
  # folder when USE THIS FOLDER is tapped, which is how kp_saf_split was granted on a run that meant kpproj. Cleared here,
  # so the state this call starts from is a fact rather than an inheritance.
  if [ "${SAF_KEEP_PICKER:-0}" != 1 ]; then
    adb shell pm clear com.google.android.documentsui >/dev/null 2>&1 || true
  fi
  adb shell input keycombination 113 59 "${K[o]}"
  for i in $(seq 1 10); do
    sleep 1
    dump_to "$tag-up" || continue
    grep -q 'package="com.google.android.documentsui"' "$OUT/$tag-up.xml" 2>/dev/null && { SAF_PICKER=1; break; }
  done
  if [ "$SAF_PICKER" != 1 ]; then
    if adb logcat -d -s KeyPort 2>/dev/null | grep -q 'folder.picker ignored, one is already open'; then
      SAF_WHY="the app refused a second folder picker ('folder.picker ignored, one is already open'), so a previous picker was never dismissed and this grant never started"
    elif adb logcat -d -s KeyPort 2>/dev/null | grep -q 'folder.picker launched'; then
      SAF_WHY="the app launched the folder picker ('folder.picker launched') but no picker window was on screen after 10s ($tag-up.xml)"
    else
      SAF_WHY="the Ctrl+Shift+O chord reached no picker and the app logged no 'folder.picker launched' ($tag-up.xml)"
    fi
    return 1
  fi
  # THE PICKER OPENS AT THE ROOTS ONCE ITS STATE IS CLEARED (measured on emulator-5554: after `pm clear` the listing is
  # Alarms|Android|...|Documents|Download), so Documents is a root row here and not a step through a remembered folder.
  # Tapped through the bar guard like any other row, because a root row that slides under the bar is the same hazard.
  saf_row_tap "$tag-docs" '^Documents$' || { SAF_WHY="the picker is on screen but no Documents row could be tapped: $SAF_TAPWHY"; return 1; }
  sleep 1
  saf_row_tap "$tag-folder" "^ *$folder\$" || {
    SAF_WHY="the picker is on screen but the '$folder' row could not be tapped: $SAF_TAPWHY"
    return 1
  }
  sleep 1
  xy=$(_saf_xy "$tag-inside" 'USE THIS FOLDER|Use this folder') || xy=""
  if [ -z "$xy" ]; then
    SAF_WHY="the picker is on screen but offers no USE THIS FOLDER ($tag-inside dump), so no folder could be chosen"
    return 1
  fi
  adb shell input tap $xy; sleep 3
  # THE GRANT DIALOG IS THE SYSTEM'S SECOND STEP ON SOME IMAGES AND ABSENT ON OTHERS: tapped when it is there, never
  # required, because requiring a step a newer image drops is how a row goes red on a working build.
  xy=$(_saf_xy "$tag-confirm" '^ALLOW$|^Allow$') && [ -n "$xy" ] && { adb shell input tap $xy; sleep 3; }
  saf_read_back "$folder" "$returns0"
}
