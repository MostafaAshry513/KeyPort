#!/usr/bin/env bash
# THE FRAMEWORK'S TIMEOUT LINE CARRIES WHO IT IS ABOUT, AND EVERY READER OF IT HAS TO SAY SO.
#
# anr_stallwatch.py already drops an "Input dispatching timed out" line unless the package name or one of the app's own
# pids is in it (anr_stallwatch.py:100-106), and its self-test carries the pair that proves it: the line naming
# app.keyport.ide fires, the line naming com.other.app does not. The monolith's ANR-INDUCE read the same line three ways
# and none of them asked who it was about, so a run where the system UI or any other process timed out could PASS that row
# with the app merely silent - another process's numbers standing in for the app's, which this tree has already rejected
# once. Both readers are proved against the same pair of lines in fixtures/anr_fw/, so they cannot drift apart.
#
# This file is deliberately small and holds one comparison: anr_fw_selftest.sh declares it as its target in
# helper_targets.py, and the mutation operator flips that comparison to prove the fixture reads what it claims.
# ---- THE FRAMEWORK'S TIMEOUT LINE CARRIES WHO IT IS ABOUT, AND EVERY READER OF IT HAS TO SAY SO ----------------------
# anr_stallwatch.py already drops an "Input dispatching timed out" line unless the package name or one of the app's own
# pids is in it (anr_stallwatch.py:100-106), and its self-test carries the pair that proves it: the line naming
# app.keyport.ide fires, the line naming com.other.app does not. The monolith's ANR-INDUCE read the same line three ways
# and none of them asked who it was about, so a run where the system UI or any other process timed out could PASS that
# row with the app merely silent - another process's numbers standing in for the app's, which this tree has already
# rejected once. The predicate lives here and is proved against fixtures/anr_fw/, so the next reader that needs it does
# not write a third version of it.
anr_fw_names_app() { # $1 = a logcat line, $2 = package (default $PKG), $3 = the app's pid(s) -> 0 when the line is this app's
  local line=$1 pkg=${2:-$PKG} pids=${3:-} lp
  [ -n "$line" ] || return 1
  # THE PACKAGE IN THE LINE, BY EXPANSION AND NOT BY A SUBSHELL GREP: one comparison, so the fixture that proves this
  # predicate can itself be proved to read it - the mutation operator flips the != below and anr_fw_selftest.sh must red.
  [ "${line#*$pkg}" != "$line" ] && return 0
  lp=$(printf '%s' "$line" | awk '{print $3}')
  [ -n "$lp" ] || return 1
  case " $pids " in *" $lp "*) return 0;; esac
  return 1
}
anr_fw_owned() { # $1 = first logcat line number (exclusive), $2 = pid(s): every timeout line at or after it that is this app's
  local from=${1:-0} pids=${2:-} line
  while IFS= read -r line; do
    case "$line" in *'Input dispatching timed out'*)
      anr_fw_names_app "$line" "$PKG" "$pids" && printf '%s\n' "$line";; esac
  done < <(tail -n +"$((from+1))" "$OUT/logcat-full.txt" 2>/dev/null)
}
anr_fw_unowned_last() { # $1 = first logcat line number (exclusive), $2 = pid(s): the LAST timeout line naming neither, or nothing
  local from=${1:-0} pids=${2:-} line last=""
  while IFS= read -r line; do
    case "$line" in *'Input dispatching timed out'*)
      anr_fw_names_app "$line" "$PKG" "$pids" || last=$line;; esac
  done < <(tail -n +"$((from+1))" "$OUT/logcat-full.txt" 2>/dev/null)
  printf '%s' "$last"
}
