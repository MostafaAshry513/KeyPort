#!/usr/bin/env bash
# AVD snapshot setup - runs once on a cache miss; the emulator snapshot taken at exit carries
# everything below, so QA runs start from a settled system instead of a first boot.
# The cache key embeds this file's content hash: change the setup (settings, fixture tree,
# picker-visible state) and every branch's cache busts. Never bump the key by hand.
set -x
adb wait-for-device
adb shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'
# animations off inside the snapshot too (the rows step also passes disable-animations)
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
# fixture tree the QA scripts open through the SAF picker; the scripts re-push the file
# themselves (idempotent), this just makes the media store and the directory warm
adb shell mkdir -p /sdcard/Documents/kpproj
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3  # zz_hidden\n        return item\n\ndef tail():\n    return item\n' > /tmp/fold.py
adb push /tmp/fold.py /sdcard/Documents/kpproj/fold.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fold.py >/dev/null 2>&1
# let GMS, media store and the package scan go idle so the restored snapshot boots quiet
for i in 1 2 3 4 5 6; do adb shell dumpsys activity lru | grep -q 'topResumedActivity' && break; sleep 5; done
sleep 20
echo "AVD snapshot setup done"
