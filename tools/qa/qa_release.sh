#!/usr/bin/env bash
# KeyPort release checks. Usage: qa_release.sh NEW.apk OLD.apk out-dir [emu|phys] [release.apk]
#  1 ABI/packaging (static, apk_check.py; arg 5 is the release APK, checked for a debug flag)       2 fresh install       3 in-place upgrade over OLD keeping settings + unsaved work
#  4 ARMv7 runtime (shell, python, guest)       Env label: EMU rows are emulator evidence (x86_64); PHYS rows come from a physical
#    device over adb and are labelled separately. ARMv7 runtime rows are only real on a physical 32-bit device (ABI list has armeabi-v7a
#    and not arm64); on an emulator they print N/A (packaging only). NEVER uninstall a device with user data before the backup step.
NEW=$1; OLD=$2; OUT=${3:-release-out}; ENV=${4:-emu}; REL=${5:-}; PKG=app.keyport.ide
# CI 2-arg form: qa_release.sh NEW.apk out  (OLD auto-detected from the workflow's apk-old/ download)
if [ $# -le 3 ] && [ ! -f "$OLD" ] && [ -f apk-old/app-debug.apk ]; then OUT=${2:-release-out}; OLD=apk-old/app-debug.apk; ENV=${3:-emu}; REL=; fi
# WHICH APK IS THE RELEASE ONE. This took the first of apk-rel/*.apk, so a directory holding two would have had one of
# them measured with no sign of the choice in any row. pick_one refuses and names both instead.
. "$(dirname "$0")/lib/pick.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
if [ -z "$REL" ]; then
  # THREE ANSWERS, THREE HANDLERS: 3 is a refusal and stops the run, 1 is "no artifact" and leaves REL empty for the rows
  # that say so, and "nobody could look" is decided HERE, before the list is handed over - a missing apk-rel/ is no
  # artifact, while a directory that exists and still lists nothing is a read that failed. The old line swallowed ls's
  # error and the two arrived as the same empty list.
  if [ -d apk-rel ]; then
    _rel_list=$(ls -1 apk-rel/*.apk 2>/dev/null)
    if [ -z "$_rel_list" ] && [ "$(ls -1 apk-rel 2>/dev/null | wc -l)" -gt 0 ]; then
      echo "qa_release: apk-rel/ holds entries and none of them is an .apk this run can read, so which APK to measure is not a reading" >&2; exit 2
    fi
  else _rel_list=; fi
  REL=$(pick_one "apk-rel/*.apk" $_rel_list) || { _rc=$?
    [ "$_rc" = 3 ] && { echo "qa_release: refusing to choose between the APKs in apk-rel/ - see the sentence above" >&2; exit 2; }
    REL=; }
fi
HERE=$(cd "$(dirname "$0")" && pwd); mkdir -p "$OUT"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail
anr_suppress "$OUT" setup || true
printf '| ID | Env | Check | Result | Evidence |\n| --- | --- | --- | --- | --- |\n' > "$OUT/results.md"
fails=0
r() { # id check result evidence
  [ "$3" = FAIL ] && fails=$((fails+1)); echo "| $1 | $LBL | $2 | $3 | $4 |" >> "$OUT/results.md"; echo "$1 $3 $4"; row_window_close; }
LBL=STATIC
python3 "$HERE/apk_check.py" "$NEW" ${OLD:+"$OLD"} ${REL:+"$REL"} | while IFS='|' read -r id res ev; do echo "| $id | STATIC | packaging | $res | $ev |" >> "$OUT/results.md"; done
grep -q '| FAIL |' "$OUT/results.md" && fails=$((fails+1))
adb wait-for-device
ABIS=$(adb shell getprop ro.product.cpu.abilist | tr -d '\r'); SDK=$(adb shell getprop ro.build.version.sdk | tr -d '\r')
if [ "$ENV" = phys ]; then LBL="PHYS($ABIS sdk$SDK)"; else LBL="EMU($ABIS sdk$SDK)"; fi
echo "device: $LBL" | tee "$OUT/device.txt"
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
DUMP_SOURCE=file   # the file, not the stream: the lib's dump() reads dump_to when this is set
txt() { adb shell "input text '${1// /%s}'"; sleep 0.8; }
kc() { adb shell input keycombination "$@"; sleep 0.9; }
alive() { adb shell pidof $PKG >/dev/null; }

boot() { adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; dump boot; grep -qE 'Ln [0-9]+, Col|Start typing' "$OUT/boot.xml" && return 0; done; return 1; }
# ---- BACKUP: before any install that could replace data, copy the app's private files off the device (debuggable build: run-as)
backup() { adb exec-out run-as $PKG tar cf - files shared_prefs 2>/dev/null > "$OUT/backup-$1.tar"; echo "$(wc -c < "$OUT/backup-$1.tar") bytes"; }
# ---- 2 FRESH INSTALL (only when the device has no KeyPort data, or the emulator): uninstall is skipped on phys unless FRESH_OK=1
if [ "$ENV" = phys ] && [ "${FRESH_OK:-0}" != 1 ] && adb shell pm list packages | grep -q "$PKG"; then
  r R-FRESH "fresh install" SKIP "physical device has KeyPort installed: not uninstalling (set FRESH_OK=1 after backup)"
else
  adb shell pm list packages | grep -q "$PKG" && backup pre-fresh >/dev/null
  adb uninstall $PKG >/dev/null 2>&1; o=$(adb install -t "$NEW" 2>&1 | tail -1)
  boot; ok=$?; shot R-FRESH
  [ $ok = 0 ] && alive && ! crashed "${ROWLOG:-}" && r R-FRESH "fresh install + first launch (editor or Welcome visible)" PASS "install: $o" || r R-FRESH "fresh install + first launch" FAIL "install: $o; boot=$ok alive=$(alive && echo y || echo n)"
fi
# ---- 3 UPGRADE: OLD -> NEW in place, no uninstall
if [ -n "$OLD" ] && [ -f "$OLD" ]; then
  [ "$ENV" = phys ] || adb uninstall $PKG >/dev/null 2>&1
  adb install -r -t "$OLD" >/dev/null 2>&1 || adb install -r -t -d "$OLD" 2>&1 | tail -1
  boot
  kc 113 42; sleep 1                                                # Ctrl+N
  for i in $(seq 1 15); do dump upg_wait >/dev/null; grep -qE 'Ln [0-9]+, Col' "$OUT/upg_wait.xml" && break; sleep 1; done; sleep 1
  txt "UPG_MARK_123"; sleep 1                                       # unsaved text, typed once the new editor has focus
  adb shell input keyevent 3; sleep 3                              # HOME: onPause saves the hot copy
  adb shell run-as $PKG sh -c "'echo {\\\"upgrade_probe\\\":1} > files/upgrade_probe.txt'" 2>/dev/null
  adb shell run-as $PKG ls files shared_prefs > "$OUT/pre-upgrade-files.txt" 2>&1
  backup pre-upgrade > "$OUT/backup-size.txt"; adb shell am force-stop $PKG
  o=$(adb install -r -t "$NEW" 2>&1 | tail -1); echo "$o" > "$OUT/upgrade-install.txt"
  if echo "$o" | grep -q Success; then
    boot; sleep 2; dump R-UPG-after; shot R-UPG-after
    p=$(adb shell run-as $PKG cat files/upgrade_probe.txt 2>/dev/null | grep -c upgrade_probe)
    [ "$p" -ge 1 ] && r R-UPG1 "in-place upgrade keeps app files/settings (probe file survived)" PASS "install: $o" || r R-UPG1 "in-place upgrade keeps app files" FAIL "probe file gone after install -r"
    grep -q 'UPG_MARK_123' "$OUT/R-UPG-after.xml" && r R-UPG2 "unsaved text restored after upgrade" PASS "UPG_MARK_123 in dump" || r R-UPG2 "unsaved text restored after upgrade" FAIL "UPG_MARK_123 not in the dump (see R-UPG-after.png and backup-pre-upgrade.tar)"
    alive && ! crashed "${ROWLOG:-}" && r R-UPG3 "no crash after upgrade launch" PASS "" || r R-UPG3 "no crash after upgrade launch" FAIL "see logcat"
  else
    r R-UPG1 "in-place upgrade" FAIL "install -r failed: $o. DO NOT uninstall: user data is in backup-pre-upgrade.tar; fix signature/versionCode continuity first"
  fi
else r R-UPG1 "in-place upgrade" SKIP "no OLD apk given"; fi
# ---- 3b RELEASE APK installs over the debug build (same key), is not debuggable, and starts
if [ -n "$REL" ] && [ -f "$REL" ]; then
  o=$(adb install -r -t "$REL" 2>&1 | tail -1); echo "$o" > "$OUT/release-install.txt"
  if echo "$o" | grep -q Success; then
    r R-REL1 "release APK installs over the debug APK in place (same cert)" PASS "install: $o"
    adb shell dumpsys package $PKG | grep -m1 -q 'DEBUGGABLE' && r R-REL2 "installed release build is not debuggable" FAIL "DEBUGGABLE flag present" || r R-REL2 "installed release build is not debuggable" PASS "no DEBUGGABLE flag in dumpsys"
    boot && alive && ! crashed "${ROWLOG:-}" && r R-REL3 "release build starts, no crash" PASS "" || r R-REL3 "release build starts, no crash" FAIL "boot failed or crash, see logcat"
    shot R-REL-after
  else r R-REL1 "release APK installs over the debug APK" FAIL "install: $o"; fi
fi
# ---- 4 ARMv7 RUNTIME (shell, python, guest)
if echo "$ABIS" | grep -q armeabi-v7a && ! echo "$ABIS" | grep -q arm64; then
  boot; kc 113 68; sleep 6; adb shell input text 'echo%sARMV7%s$0%s$%28uname%s-m%29'; adb shell input keyevent 66; sleep 3; dump R-ARM-shell; shot R-ARM-shell
  grep -q 'ARMV7' "$OUT/R-ARM-shell.xml" && r R-ARM1 "ARMv7 shell prompt runs (busybox ash)" PASS "ARMV7 echo in the terminal dump" || r R-ARM1 "ARMv7 shell prompt runs" FAIL "no ARMV7 echo visible; see R-ARM-shell.png"
  grep -qE 'UnsatisfiedLinkError|libbusybox' "$OUT/logcat-full.txt" && r R-ARM1b "no native link error for busybox" FAIL "$(grep -m1 -E 'UnsatisfiedLinkError' "$OUT/logcat-full.txt" | cut -c1-200)" || r R-ARM1b "no native link error" PASS ""
  boot; kc 113 42; txt "print(len([1,2]))"; sleep 12; kc 57 36; sleep 6; dump R-ARM-py; shot R-ARM-py
  grep -qE 'chaquopy.*(Error|Exception)|ModuleNotFoundError|pylsp.*(error|Traceback)' "$OUT/logcat-full.txt" && r R-ARM2 "Python runtime (Chaquopy) on ARMv7" FAIL "$(grep -m1 -E 'ModuleNotFoundError|Traceback|chaquopy' "$OUT/logcat-full.txt" | cut -c1-200)" || r R-ARM2 "Python runtime (Chaquopy) loads on ARMv7 (no error in logcat; hover Alt+H shown in R-ARM-py.png)" PASS "judge R-ARM-py.png"
  boot; kc 113 59 44; sleep 1; txt "Link Self-Test"; adb shell input keyevent 66; sleep 25
  for k in "link-selftest ok" "link-multi ok" "link-mirror ok"; do grep -q "$k" "$OUT/logcat-full.txt" && r "R-ARM3-${k// /_}" "guest/link: $k" PASS "logcat" || r "R-ARM3-${k// /_}" "guest/link: $k" FAIL "not in logcat"; done
else
  r R-ARM "ARMv7 runtime (shell, python, guest)" N/A "not a 32-bit-only device (abilist=$ABIS): ARMv7 packaging checked statically; runtime needs a physical armeabi-v7a device (run this script with ENV=phys on it and label the evidence PHYS)"
fi
kill $LCPID 2>/dev/null
echo "release checks: $fails FAIL" | tee -a "$OUT/results.md"
[ "$fails" = 0 ]
