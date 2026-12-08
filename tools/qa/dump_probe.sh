#!/usr/bin/env bash
# dump_probe.sh - count how often the dump command actually fails, so we know whether tonight's greens were at risk.
#
# WHY THIS EXISTS
#   The dump helper now refuses a dump it cannot prove happened, which turns a silent stale screen into a NO-SIGNAL. That
#   is the right behaviour and it says nothing about how often the old helper was reading the previous screen. This probe
#   answers that with a number: it dumps in the two windows where a failure is plausible - immediately after a cold start,
#   while the app is still coming up, and in a settled app as the baseline - and records for every attempt whether the
#   command failed, exited 0 and wrote nothing, returned something older than the request, or was fine.
#
#   Until this has been run once on the tree that produced a green, that green is a green of unknown exposure. The line to
#   paste into the record is the summary this prints.
#
# USAGE
#   bash tools/qa/dump_probe.sh [COLD] [SETTLED]
#     COLD     attempts right after a force-stop and relaunch (default 20)
#     SETTLED  attempts in a settled app, the baseline (default 20)
#   Environment: PKG (default app.keyport.ide), OUT (default qa-out/dump-probe), DUMP_ADB (default adb)
#
#   Prints one line per attempt, then: "dump_probe: cold A attempts, B failures (reasons); settled C attempts, D failures"
set -u
PLAN=0
if [ "${1:-}" = --plan ]; then PLAN=1; shift; fi
COLD=${1:-20}
SETTLED=${2:-20}
PKG=${PKG:-app.keyport.ide}
OUT=${OUT:-qa-out/dump-probe}
if [ "$PLAN" = 1 ]; then
  # Reachability, and a plan a person can read before running it on a device: qa-host calls this, the device run is on
  # demand. Nothing here touches adb.
  echo "dump_probe plan: PKG=$PKG OUT=$OUT cold=$COLD attempts, settled=$SETTLED attempts, device /sdcard/u.xml"
  exit 0
fi
mkdir -p "$OUT"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/dump.inc.sh"
DUMP_TRIES=1     # the probe wants the first attempt's outcome, not a retried success
DUMP_SETTLE=0

cold_fail=0; cold_n=0; settled_fail=0; settled_n=0
: > "$OUT/attempts.txt"

one() { # phase n
  local phase=$1 n=$2
  if dump "${phase}${n}" >/dev/null; then
    printf '%s %s ok\n' "$phase" "$n" >> "$OUT/attempts.txt"
    return 0
  fi
  printf '%s %s FAIL %s\n' "$phase" "$n" "$(dump_reason)" >> "$OUT/attempts.txt"
  return 1
}

echo "cold start: $PKG, $COLD attempts immediately after a relaunch"
for i in $(seq 1 "$COLD"); do
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1
  cold_n=$((cold_n + 1))
  one cold "$i" || cold_fail=$((cold_fail + 1))
done

echo "settled: $SETTLED attempts with the app left alone"
sleep 5
for i in $(seq 1 "$SETTLED"); do
  settled_n=$((settled_n + 1))
  one settled "$i" || settled_fail=$((settled_fail + 1))
done

reasons() { grep "^$1 .* FAIL" "$OUT/attempts.txt" | sed 's/.* FAIL //' | sort | uniq -c | sort -rn | tr '\n' ';'; }
echo
echo "dump_probe: cold $cold_n attempts, $cold_fail failures ($(reasons cold)); settled $settled_n attempts, $settled_fail failures ($(reasons settled))"
echo "per attempt: $OUT/attempts.txt"
[ "$cold_fail" = 0 ] && [ "$settled_fail" = 0 ]
