# skipaf.inc.sh - dismissing the app's own "Allow all files access?" prompt, and proving it went away.
#
# WHY THIS IS A LIBRARY. Eight row scripts carried the same line:
#
#   skipaf() { texts af | grep -q 'Allow all files access?' && { tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; sleep 2; }; return 0; }
#
# The press is blind and the return is always 0: a dialog that stayed on screen reads exactly like one that went away, and
# the row below it then judges whatever the prompt is covering. One of the nine copies - bigfile_rows.sh's - was already
# the right shape: probe, check the dialog is there, tap, read again, and name the failure when it is still up. That copy is
# this file, so the tree stops having two answers and a reader who has read one has read all of them.
#
# THE DUMP IS THE LIBRARY'S OWN. The one-liners called the driver's `texts`, which is the hidden-contract shape openfile
# records: a driver that sources this file without defining `texts` would die at the first read with command not found and
# the row would report the product as broken. dump_to comes from lib/dump.inc.sh, which is sourced here.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/dump.inc.sh"

skipaf() { # -> 0 when the prompt is gone or was never up; 1 with SKIPAF_WHY when it is still on screen
  SKIPAF_WHY=""
  dump_to af >/dev/null 2>&1 || { SKIPAF_WHY="the dump before the dismissal was not written (dump af), so whether the prompt was up was not measured"; return 1; }
  grep -q 'Allow all files access' "$OUT/af.xml" 2>/dev/null || return 0
  # BIGFILE'S TWO FALLBACKS ARE KEPT, BECAUSE THEY ARE WHAT ITS COPY DID. A driver that defines control_tap gets its
  # press; a driver that does not gets the same tap the one-liners sent; and a prompt whose button cannot be tapped is
  # dismissed with Back before the row is told the dismissal failed - which is what the strongest copy did and the
  # one-liners never did.
  if declare -F control_tap >/dev/null && control_tap afn 'NOT NOW'; then sleep 2
  elif tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; then sleep 2
  else adb shell input keyevent 4; sleep 2; fi
  sleep 2
  dump_to af2 >/dev/null 2>&1 || { SKIPAF_WHY="the dump after NOT NOW was not written (dump af2), so whether the prompt went away was not measured"; return 1; }
  if grep -q 'Allow all files access' "$OUT/af2.xml" 2>/dev/null; then
    SKIPAF_WHY="the all-files prompt is still up after NOT NOW (dump af2), so the row below it would be judging the prompt and not the app"
    return 1
  fi
  return 0
}
