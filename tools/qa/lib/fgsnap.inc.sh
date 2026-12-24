# fgsnap.inc.sh - the foreground probe, one copy.
#
# WHY. Twenty-seven scripts carried these two functions and they had drifted into four bodies, and the body most of them
# carried read a dump the attempt had not written: uiautomator's failure is silent, /sdcard/fg.xml kept the previous
# screen, and fg_wait's grep then found the app in a screen from an earlier moment. r16_rows.sh's picker row uses that
# flag to choose between "the scan shows nothing" (a product FAIL) and "the picker never came back" (NO-SIGNAL), so the
# stale dump was choosing which verdict the row was allowed to write.
#
# WHAT IT DOES. fgsnap echoes the focused window, the resumed activity and the top three packages in the UI dump, after
# removing the device file, so a failed dump yields no package lines rather than the last screen's. fg_wait retries it up
# to six times over six seconds and returns 0 only when the fragment is in what this attempt read.
#
# Needs: adb, $OUT. Nothing else - lib_closure_check reads this file for what it calls.
fgsnap() { { adb shell rm -f /sdcard/fg.xml; adb shell dumpsys window | grep -m1 mCurrentFocus; adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; adb shell uiautomator dump /sdcard/fg.xml >/dev/null 2>&1; adb exec-out cat /sdcard/fg.xml 2>/dev/null | grep -o 'package="[^"]*"' | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out; for i in 1 2 3 4 5 6; do out=$(fgsnap); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
