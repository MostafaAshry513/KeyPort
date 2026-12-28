#!/usr/bin/env bash
# device_select.inc.sh - one device for this leg, chosen before anything is measured, or no leg at all.
#
# WHY. Every leg calls `adb` bare. On a machine with two devices in `adb devices` - measured 2026-12-25: emulator-5554
# device and emulator-5556 offline - every adb command fails with "more than one device/emulator", `am start` answers
# "Activity does not exist", the dumps come back empty, and twenty rows report NO-SIGNAL or a product that measured zero.
# A run like that is worse than a run that did not happen: it looks like a verdict.
#
# WHAT THIS DOES. device_select_require reads ANDROID_SERIAL, or accepts exactly one `device` line from `adb devices`, and
# sets ADB to "adb -s <serial>". Anything else - zero devices, two devices, an offline-only list - refuses ONCE, in one
# line, with exit 2, before the leg has measured anything. A leg that cannot name its device must not produce rows.
#
# THE LINE IT PRINTS. Every leg that calls this says which device it ran on, so a run's log answers "on what" without a
# reader having to infer it from a serial somewhere in an artifact name.
# A LEG THAT CANNOT MEASURE SAYS SO IN A FORM A READER CAN ACT ON. THE MARKER IS THE FIRST TOKEN, and mutation_harness.py
# reads it: a self-test that sources a rows script for its functions and lands here has NOT failed to fail - it never got a
# device - and the harness reports it as ABSTAINED, named with this reason, instead of "could not be made to fail". That
# collapse redded the full gate on 40c050b9 over bracket_selftest.sh, which tests a pure predicate and needs no device at
# all; the fixture no longer asks for one (BRACKET_ROWS_LIB), and this line is what keeps the next one honest.
#
# The text "device: REFUSED" is kept verbatim: it is the sentence a human reads in a leg's log, and the marker is added in
# front of it rather than replacing it.
device_abstain() { # $1 = the reason, in one sentence, ending in what was therefore not measured
  echo "SUBJECT-ABSTAINED: device: REFUSED - $1" >&2
  exit 2
}

device_select_require() {
  local serial="${ANDROID_SERIAL:-}" list n
  if [ -z "$serial" ]; then
    list=$(${ADB_BIN:-adb} devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }')
    n=$(printf '%s\n' "$list" | grep -c . )
    if [ "$n" != 1 ]; then
      device_abstain "no single device: adb reports $n (${list:-none}${ANDROID_SERIAL:+; ANDROID_SERIAL=$ANDROID_SERIAL}) and ANDROID_SERIAL is unset; nothing in this leg was measured"
    fi
    serial="$list"
  fi
  ADB="${ADB_BIN:-adb} -s $serial"
  export ADB
  echo "device: $serial"
}
