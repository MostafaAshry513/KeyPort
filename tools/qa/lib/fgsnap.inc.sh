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
#
# THE ADB IS THE CALLER'S, NOT A BARE `adb`. Every script here sets ADB=${ADB:-adb} so a box carrying two devices measures
# the one it was told to measure; a bare `adb` in this file probes whichever device adb picked and reports on a screen the
# row never touched. ready.inc.sh's _fresh_fg had that right and this file did not, which is one of the ways two copies of
# one probe drift apart: they are equal until the day the box has two devices.
#
# `fgsnap focus` IS THE SAME PROBE WITHOUT THE UI DUMP, for the callers that wait inside a budget. The two dumpsys lines
# are read live on every call, so there is no file for them to be stale from, and a wait that retries six times cannot pay
# two to three seconds a retry for a package list it never reads. The default stays full, because the package list is the
# fact r16_rows.sh's picker row decides on.
fgsnap() { # [focus] : the focused window and the resumed activity, plus (unless "focus") the top packages in a fresh dump
  local A=${ADB:-adb}
  if [ "${1:-}" = focus ]; then
    { $A shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus
      $A shell dumpsys activity activities 2>/dev/null | grep -m1 -E 'topResumedActivity|mResumedActivity'; } 2>/dev/null
    return 0
  fi
  { $A shell rm -f /sdcard/fg.xml; $A shell dumpsys window | grep -m1 mCurrentFocus; $A shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; $A shell uiautomator dump /sdcard/fg.xml >/dev/null 2>&1; $A exec-out cat /sdcard/fg.xml 2>/dev/null | grep -o 'package="[^"]*"' | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; $2 = focus to skip the UI dump; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out mode=""; if [ "${2:-}" = focus ]; then mode=focus; fi
  for i in 1 2 3 4 5 6; do out=$(fgsnap $mode); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
