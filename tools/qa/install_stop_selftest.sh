#!/usr/bin/env bash
# install_stop_selftest.sh - the APK that never reached the device: a precondition row, adb's own words, and exit 2.
#
# WHY THE SUBJECT IS A FAKE ADB. The defect is a real leg on a real device refusing a downgrade, and that cannot be
# reproduced here. What can be proven here is the part the leg got wrong: what the stop writes, what it exits, whether
# the reason survives, and whether a two-word ADB still reaches the device. The fake adb says exactly what the real one
# said on 2026-12-28 - INSTALL_FAILED_VERSION_DOWNGRADE, because the device carried versionCode 2335 and the APK under
# test was older - so the cell this selftest reads is the cell that run should have produced.
#
# SABOTAGE=1 puts the old line back (FAIL, no reason, exit 1) and the cases below must red, which is the only thing that
# makes them evidence: a switch that cannot fail proves nothing.
set -u
cd "$(dirname "$0")/../.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

mkdir -p "$tmp/bin" "$tmp/out"
cat > "$tmp/bin/adb" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_LOG"
[ "${FAKE_MODE:-fail}" = ok ] && exit 0
printf 'adb: failed to install %s: Failure [INSTALL_FAILED_VERSION_DOWNGRADE: Downgrade detected: Update version code 2334 is older than current 2335]\n' "${4:-apk}" >&2
exit 1
FAKE
chmod +x "$tmp/bin/adb"

if [ "${SABOTAGE:-0}" = 1 ]; then
  echo "install stop selftest: SABOTAGE=1 - the old stop is the subject, and every case below must red"
  # THE OLD STOP, SPELLED ACROSS THREE LINES. Written on one line it is a row write and an exit 1 in the same line, which
  # is the shape row_exit_check.py counts - and that check reads this file too, so the sabotage would have been the one
  # remaining finding in the tree it is meant to prove.
  subject='install_or_stop() {
  echo "| install | APK install | FAIL | adb install failed |" >> "$OUT/results.md"
  exit 1
}'
else
  subject='. tools/qa/lib/apk_arg.inc.sh'
fi

run() { # $1 = mode, $2 = ADB value, $3 = whether OUT is set
  rm -f "$tmp/argv" "$tmp/out/results.md"
  local out_env="OUT=$tmp/out"
  [ "${3:-set}" = unset ] && out_env=""
  env PATH="$tmp/bin:$PATH" FAKE_LOG="$tmp/argv" FAKE_MODE="$1" ADB="$2" $out_env \
    bash -c "$subject; APK=/tmp/fake.apk; LCPID=; install_or_stop \"\$APK\"; echo CONTINUED" \
    >"$tmp/stdout" 2>"$tmp/stderr"
  echo $?
}

rc=$(run fail "$tmp/bin/adb"); led="$tmp/out/results.md"
check 'a failed install exits 2, not 1'                       "[ '$rc' = 2 ]"
check 'and it does not continue into the rows below'          "! grep -q CONTINUED '$tmp/stdout'"
check 'the row it writes is a precondition, not a product FAIL' "grep -q '| install | APK install | MANUAL | NO-SIGNAL: the APK never reached the device' '$led'"
check 'and the cell carries adb own words'                    "grep -q 'INSTALL_FAILED_VERSION_DOWNGRADE' '$led'"
check 'and the return code adb gave'                          "grep -q 'returned 1' '$led'"
check 'the ledger is printed, so the reason reaches the log'  "grep -q 'NO-SIGNAL: the APK never reached the device' '$tmp/stdout'"

rc=$(run ok "$tmp/bin/adb")
check 'an install that worked returns and the leg continues'  "[ '$rc' = 0 ] && grep -q CONTINUED '$tmp/stdout'"
check 'and it writes no row of its own'                       "[ ! -s '$tmp/out/results.md' ]"

rc=$(run fail "$tmp/bin/adb -s emulator-5554")
check 'a two-word ADB still reaches the device'               "[ '$rc' = 2 ] && grep -q '^-s emulator-5554 install -r -t /tmp/fake.apk$' '$tmp/argv'"

rc=$(run fail "$tmp/bin/adb" unset)
check 'no output directory is said out loud, not written to /'  "[ '$rc' = 2 ] && grep -q 'install_or_stop:' '$tmp/stderr' && [ ! -e /results.md ]"

# ---- THE DEVICE THAT INSTALLS AND CANNOT DUMP: THE STOP THAT SAVES THE OTHER NINETEEN INSTALLS ----
# On the MB2 leg (2026-12-29) uiautomator returned a null root node and exit 0 for the whole leg. The dump helper named it
# 32 times and no script could see the previous script's verdict, so 20 scripts each installed the APK and then abstained
# for the same cause. The marker is what carries that fact across scripts; these two cases are the pair that makes it
# evidence - one leg's marker stops the install, another leg's marker does not.
leg_here="${GITHUB_RUN_ID:-local}:${GITHUB_JOB:-local}"
mkmark() { # leg -> the marker an exhausted dump leaves
  printf 'leg=%s\ndevice=%s\ndump=probe1\nattempts=5\nsettle=1\nat=%s\nreason=%s\n' \
    "$1" "$tmp/bin/adb" "$(date +%s)" \
    'the dump wrote nothing to /sdcard/u.xml and still exited 0: ERROR: null root node returned by UiTestAutomationBridge.' \
    > "$tmp/out/device-cannot-dump.txt"
}
mkmark "$leg_here"
rc=$(run ok "$tmp/bin/adb")
check 'a device that could not be read earlier in the leg stops the install' \
  "[ '$rc' = 2 ] && ! grep -q ' install ' '$tmp/argv' 2>/dev/null"
check 'and the cell quotes the dump helper own sentence' \
  "grep -q 'null root node returned by UiTestAutomationBridge' '$tmp/out/results.md'"
check 'and it says a re-install cannot change it' \
  "grep -q 'a re-install cannot change a device that answers adb and cannot dump' '$tmp/out/results.md'"
mkmark "some-other-run:some-other-job"
rc=$(run ok "$tmp/bin/adb")
check 'a marker from another leg does not stop this one' \
  "[ '$rc' = 0 ] && grep -q 'install -r -t /tmp/fake.apk' '$tmp/argv' && grep -q CONTINUED '$tmp/stdout'"
check 'and the foreign marker is deleted, so it cannot stop a later leg' \
  "[ ! -e '$tmp/out/device-cannot-dump.txt' ]"

echo "install stop selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
