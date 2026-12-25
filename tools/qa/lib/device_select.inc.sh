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
device_select_require() {
  local serial="${ANDROID_SERIAL:-}" list n
  if [ -z "$serial" ]; then
    list=$(${ADB_BIN:-adb} devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }')
    n=$(printf '%s\n' "$list" | grep -c . )
    if [ "$n" != 1 ]; then
      echo "device: REFUSED - no single device: adb reports $n (${list:-none}${ANDROID_SERIAL:+; ANDROID_SERIAL=$ANDROID_SERIAL}) and ANDROID_SERIAL is unset; nothing in this leg was measured" >&2
      exit 2
    fi
    serial="$list"
  fi
  ADB="${ADB_BIN:-adb} -s $serial"
  export ADB
  echo "device: $serial"
}
