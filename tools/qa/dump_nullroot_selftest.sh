#!/usr/bin/env bash
# dump_nullroot_selftest.sh - a null root is a race, not a verdict. Measured on the host with a fake adb; no device.
#
# THE PROPERTY. 61 registered-but-never-fetched dumps in one walk all sat within 12 s of an app kill, start or close
# transition: the window was being rebuilt while uiautomator asked for it. So a null root is retried a short number of
# times, and the device is called WEDGED only when the null root PERSISTS with a stable window list and the process alive.
#
# WHAT THE CASES PROVE. (1) one null root then a good dump -> the dump succeeds and the device is NOT marked wedged;
# (2) a null root that persists with a stable window and a live process -> the device IS marked wedged, and the reason
# carries the window and the alive check; (3) a null root that persists but with a CHANGING window list -> not wedged,
# because that is a rebuild, not a dead reader.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

. tools/qa/lib/device_mark.inc.sh
. tools/qa/lib/dump.inc.sh

n=0; bad=0
check() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; else echo "  ok   $1"; fi; }

# ---- the fake adb -------------------------------------------------------------------------------------------
# FAKE_MODE=good      : the dump writes a hierarchy and the read-back returns it
# FAKE_MODE=null-then : the first dump writes nothing and says "null root node", the second writes a hierarchy
# FAKE_MODE=null-always: every dump writes nothing; FAKE_WIN picks the window line, FAKE_ALIVE the pidof answer
mkfake() {
  local d=$1
  mkdir -p "$d"
  cat > "$d/adb" <<'FAKE'
#!/usr/bin/env bash
args="$*"
case "$args" in
  *"uiautomator dump"*)
    case "${FAKE_MODE:-good}" in
      good) printf 'UI hierchary dumped to: /sdcard/u.xml\n'; exit 0 ;;
      null-then)
        if [ ! -f "${FAKE_STATE}/first" ]; then : > "${FAKE_STATE}/first"; printf 'ERROR: null root node returned by UiTestAutomationBridge\n'; exit 0; fi
        printf 'UI hierchary dumped to: /sdcard/u.xml\n'; exit 0 ;;
      null-always) printf 'ERROR: null root node returned by UiTestAutomationBridge\n'; exit 0 ;;
      null-for)
        n=0; [ -f "${FAKE_STATE}/n" ] && n=$(cat "${FAKE_STATE}/n")
        n=$((n+1)); printf '%s' "$n" > "${FAKE_STATE}/n"
        if [ "$n" -le "${FAKE_NULLS:-2}" ]; then printf 'ERROR: null root node returned by UiTestAutomationBridge\n'; exit 0; fi
        printf 'UI hierchary dumped to: /sdcard/u.xml\n'; exit 0 ;;
    esac ;;
  *"test -s"*) case "${FAKE_MODE:-good}" in
      good) exit 0 ;;
      null-then) [ -f "${FAKE_STATE}/first" ] && exit 0 || exit 1 ;;
      null-for) n=0; [ -f "${FAKE_STATE}/n" ] && n=$(cat "${FAKE_STATE}/n"); [ "$n" -gt "${FAKE_NULLS:-2}" ] && exit 0 || exit 1 ;;
      *) exit 1 ;; esac ;;
  *"date +%s"*) printf '1000\n' ;;
  *"stat -c %Y"*) printf '1000\n' ;;
  *"pidof"*) [ "${FAKE_ALIVE:-1}" = 1 ] && { printf '4242\n'; exit 0; } || exit 1 ;;
  *"dumpsys window"*) printf '%s\n' "${FAKE_WIN:-mCurrentFocus=Window{a1 u0 app.keyport.ide/app.keyport.ide.MainActivity}" ;;
  *"exec-out cat"*) printf "<?xml version='1.0'?><hierarchy rotation=\"0\"><node text=\"ok\"/></hierarchy>\n" ;;
  *"shell rm -f"*) exit 0 ;;
  *) exit 0 ;;
esac
FAKE
  chmod +x "$d/adb"
}

run_dump() { # mode [win] [alive] [nulls]
  local mode=$1 win=${2:-} alive=${3:-1} nulls=${4:-2}
  local t; t=$(mktemp -d)
  mkfake "$t/bin"; mkdir -p "$t/state"
  mkdir -p "$t/out"
  OUT=$t/out FAKE_STATE=$t/state FAKE_MODE=$mode FAKE_WIN=$win FAKE_ALIVE=$alive FAKE_NULLS=$nulls \
    DUMP_ADB="$t/bin/adb" DUMP_ATTEMPTS=4 DUMP_SETTLE=0 DUMP_NULLROOT_POLL_T=15 DUMP_NULLROOT_POLL_MS=500 \
    bash -c '. tools/qa/lib/device_mark.inc.sh; . tools/qa/lib/dump.inc.sh; dump_to probe; printf "%s" "${DUMP_WAITED:-}" > "'"$t"'/out/waited.txt"; printf "%s" "${DUMP_REASON:-}" > "'"$t"'/out/reason.txt"' >/dev/null 2>&1
  echo "$t"
}

# ---- 1. one null root, then a good dump: retried, and NOT wedged --------------------------------------------
t=$(run_dump null-for '' 1 4)
check 'a null root that clears after 4 polls still produces a dump' "[ -s '$t/out/probe.xml' ]"
check 'and it is not a wedge'                                       "[ ! -s '$t/out/device-wedged.txt' ]"
# THE WAITED TIME IS A READING, so the case asserts a number rather than the presence of a phrase: four null polls at
# 500 ms is at least 2 s, and DUMP_WAITED is what a row prints.
check 'and the waited time is a real number of seconds'             "[ -n \"\$(cat '$t/out/waited.txt' 2>/dev/null)\" ] && [ \"\$(cat '$t/out/waited.txt')\" -ge 2 ]"
# THE REASON MUST BE EMPTY AFTER A RECOVERY. A row builds its NO-SIGNAL text from dump_reason, so a reason that keeps the
# failure sentence makes a dump that came back read as "the screen could not be read" - the poll worked and the row abstained.
check 'and the reason is empty once the root came back'              "[ ! -s '$t/out/reason.txt' ]"
rm -rf "$t"

# ---- 2. a null root that persists, window stable, process alive: WEDGED -------------------------------------
t=$(run_dump null-always 'mCurrentFocus=Window{a1 u0 app.keyport.ide/app.keyport.ide.MainActivity}' 1)
check 'a persistent null root with a stable window is a wedge'    "[ -s '$t/out/device-wedged.txt' ]"
check 'and the reason names the window list'                      "grep -q 'window list stable' '$t/out/device-wedged.txt'"
check 'and the reason names the alive check'                      "grep -q 'process alive' '$t/out/device-wedged.txt'"
rm -rf "$t"

# ---- 3. a null root that persists but the window keeps changing: NOT a wedge --------------------------------
t=$(mktemp -d); mkfake "$t/bin"; mkdir -p "$t/state"; mkdir -p "$t/out"
OUT=$t/out FAKE_STATE=$t/state FAKE_MODE=null-always FAKE_ALIVE=1 \
  DUMP_ADB="$t/bin/adb" DUMP_ATTEMPTS=4 DUMP_SETTLE=0 DUMP_NULLROOT_POLL_T=2 DUMP_NULLROOT_POLL_MS=500 \
  bash -c '. tools/qa/lib/device_mark.inc.sh; . tools/qa/lib/dump.inc.sh; FAKE_WIN="mCurrentFocus=Window{a1 u0 app.keyport.ide/.MainActivity}" dump_to probe' >/dev/null 2>&1
check 'a changing window list is a rebuild, not a wedge'          "! device_wedged"
rm -rf "$t"

# ---- 4. a null root that persists with the process GONE: not a wedge by this rule --------------------------
t=$(run_dump null-always 'mCurrentFocus=Window{a1 u0 app.keyport.ide/app.keyport.ide.MainActivity}' 0)
check 'a dead process is not a wedge by this rule'                "[ ! -s '$t/out/device-wedged.txt' ]"
rm -rf "$t"

echo "dump null-root selftest: $((n-bad)) passed, $bad failed"
[ "$bad" = 0 ]
