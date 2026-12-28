#!/usr/bin/env bash
# device_guard: is the device still there, asked before a leg judges anything it read from it?
#
# WHY THIS EXISTS. A device leg reads the screen and the app's log, and when adb loses the device between two calls those
# reads come back empty. The row then reports a product failure about a screen it never saw - the shape this suite has been
# removing all day, one layer out: the instrument went quiet and the row spoke. The guard asks the question once, in one
# place, and a leg that fails it writes one NO-SIGNAL row per cell and stops: no device is a fact about the run, not about
# the build.
#
# WHAT IT ASKS, AND WHY BOTH PARTS. adb must list a device in state `device` - not `offline`, not `unauthorized`, not a
# stale entry - AND a shell round-trip must answer inside the timeout. A listed-but-offline device passes the first test and
# answers nothing, which is exactly the state that produced the empty reads this guard exists to name.
#
# IT IS DELIBERATELY SMALL AND SEPARATE FROM THE BIGGER GUARD WORK. This is the minimum that makes the next reading of a
# surface honest: it does not retry, it does not re-plug, and it does not decide whether a run is worth starting. It answers
# one question at the point a leg is about to read, and the leg turns the answer into NO-SIGNAL rows.

. "$(dirname "${BASH_SOURCE[0]}")/adb_argv.inc.sh"   # ADB is a command and its arguments: see lib/adb_argv.inc.sh

DEVICE_GUARD_WHY=''

device_guard() { # [timeout seconds] -> 0 when the device answers; 1 with DEVICE_GUARD_WHY set when it does not
  local t=${1:-10} out
  local -a adb; adb_argv adb
  DEVICE_GUARD_WHY=''
  out=$("${adb[@]}" devices 2>&1) || true
  if ! printf '%s\n' "$out" | grep -qE '^[^[:space:]]+[[:space:]]+device$'; then
    DEVICE_GUARD_WHY="adb reports no device in state 'device' (adb devices said: $(printf '%s' "$out" | tr '\n' '|')), so this leg had nothing to read and no cell below was measured"
    return 1
  fi
  if ! timeout "$t" "${adb[@]}" shell true >/dev/null 2>&1; then
    DEVICE_GUARD_WHY="adb lists a device but a shell round-trip did not answer within ${t}s, so the device was not usable this run and no cell below was measured"
    return 1
  fi
  return 0
}

device_guard_abstain() { # <row id>... -> one NO-SIGNAL row per cell, all carrying the guard's own sentence
  local r
  for r in "$@"; do
    resn "$r" "the claim this cell makes about the product" "${DEVICE_GUARD_WHY:-the device was not there, and the guard recorded no reason}"
  done
}

# PROVABLE WITHOUT A DEVICE, because the states it names are the ones a device is in when it is not there: no device listed,
# a listed-but-offline one, and a working one. The adb is a stub on PATH, so the guard is driven the way a leg drives it.
device_guard_selftest() {
  local bad=0 n=0 t oldpath
  t=$(mktemp -d); oldpath=$PATH
  _c() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  # %b, NOT %s: the fixture writes a real tab, because a literal backslash-t is not the whitespace adb prints.
  _stub() { mkdir -p "$t/bin"; printf '#!/bin/sh\ncase "$1" in\n  devices) printf "%%b\\n" "%s" ;;\n  shell) %s ;;\nesac\n' "$1" "$2" > "$t/bin/adb"; chmod +x "$t/bin/adb"; }
  ADB="$t/bin/adb"; PATH="$t/bin:$PATH"
  _stub 'List of devices attached' 'exit 1'
  _c 'no device listed is a refusal'            '! device_guard 2'
  _c 'and the reason says adb listed none'      'case "$DEVICE_GUARD_WHY" in *"no device in state"*) : ;; *) false ;; esac'
  _stub 'emulator-5554\toffline' 'exit 0'
  _c 'an offline device is a refusal'           '! device_guard 2'
  _stub 'emulator-5554\tdevice' 'exit 0'
  _c 'a device that answers passes'             'device_guard 2'
  _stub 'emulator-5554\tdevice' 'sleep 5'
  _c 'a device that will not answer is a refusal' '! device_guard 1'
  _c 'and the reason says the round-trip failed' 'case "$DEVICE_GUARD_WHY" in *"did not answer"*) : ;; *) false ;; esac'
  PATH=$oldpath
  rm -rf "$t"
  echo "device guard selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${DEVICE_GUARD_SELFTEST:-}" = 1 ]; then device_guard_selftest; exit $?; fi
