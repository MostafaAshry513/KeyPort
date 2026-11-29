#!/usr/bin/env bash
set -euo pipefail
SDK=${ANDROID_SDK_ROOT:-"$HOME/android-sdk"}
export ANDROID_HOME="$SDK" ANDROID_SDK_ROOT="$SDK"
export ANDROID_AVD_HOME=${ANDROID_AVD_HOME:-"$HOME/.android/avd"}
export PATH="$SDK/platform-tools:$SDK/emulator:$PATH"
AVD=keyport-ci
RUNDIR="$HOME/.keyport-devmachine"
mkdir -p "$RUNDIR"
if ! test -e /dev/kvm; then
  echo 'Missing /dev/kvm. Create the Codespace with the requested KVM device mapping; refusing slow software emulation.' >&2
  exit 1
fi
if adb devices | grep -q '^emulator-[0-9][0-9]*[[:space:]]*device$' && adb shell getprop sys.boot_completed 2>/dev/null | grep -q '^1$'; then
  echo 'Emulator already booted.'
  adb devices -l
  exit 0
fi
if pgrep -af "emulator.*-avd $AVD" >/dev/null; then
  echo 'Emulator process exists; waiting for boot.'
else
  nohup emulator -avd "$AVD" -no-window -gpu swiftshader_indirect -noaudio -no-snapshot-save -no-boot-anim -camera-back none -accel on >"$RUNDIR/emulator.log" 2>&1 < /dev/null &
  echo "Started $AVD (PID $!). Log: $RUNDIR/emulator.log"
fi
adb wait-for-device
until adb shell getprop sys.boot_completed 2>/dev/null | grep -q '^1$'; do sleep 2; done
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb devices -l
