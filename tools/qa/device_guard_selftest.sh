#!/bin/sh
# Proves device_guard_rows in both directions, on a fake adb rather than a device.
#
# THE TWO DIRECTIONS ARE THE WHOLE POINT: a device that is gone must produce a NO-SIGNAL row per remaining id with a
# count, and an app that is dead on a device that is still there must NOT be touched by this guard - the emitters turn
# a dead app into a FAIL, and a guard that answered NO-SIGNAL for it would swallow every crash the suite hunts.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
fails=0; total=0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# THE FAKE ADB. `get-state` answers what the case wants; nothing else is called by the guard.
cat > "$tmp/bin/adb" <<'FAKE'
#!/bin/sh
case "$1" in
  get-state) [ "${FAKE_STATE:-device}" = device ] && { echo device; exit 0; } || { echo "error: no devices/emulators found" >&2; exit 1; } ;;
  *) exit 0 ;;
esac
FAKE
chmod +x "$tmp/bin/adb"
PATH="$tmp/bin:$PATH"; export PATH

# THE STUB EMITTER records what the guard asked for. The guard's contract is which rows it writes and why, not how the
# row is rendered - that is resn's job and row_cells_selftest covers it.
ROWS="$tmp/rows.txt"; : > "$ROWS"
resn() { printf '%s|%s|%s\n' "$1" "$2" "$3" >> "$ROWS"; }

. "$HERE/lib/device_guard.inc.sh"

chk() { total=$((total+1)); if [ "$2" = 1 ]; then printf '  PASS  %s\n' "$1"; else printf '  FAIL  %s   %s\n' "$1" "${3:-}"; fails=$((fails+1)); fi; }

# 1. DEVICE GONE -> one NO-SIGNAL row per id, a count, and rc 0 so the caller can stop.
: > "$ROWS"
FAKE_STATE=gone device_guard_rows "the typedef rows" T1 T2 T3; rc=$?
n=$(wc -l < "$ROWS" | tr -d ' ')
chk "the device gone writes one row per remaining id" "$([ "$n" = 3 ] && echo 1 || echo 0)" "wrote $n"
chk "it returns 0 so the caller stops measuring" "$([ "$rc" = 0 ] && echo 1 || echo 0)" "rc=$rc"
chk "every row names the device rather than the app" "$(grep -c 'the device was gone' "$ROWS" | grep -q '^3$' && echo 1 || echo 0)" "$(head -1 "$ROWS")"
chk "the row carries the count of rows it covered" "$(grep -c '3 row(s) skipped' "$ROWS" | grep -q '^3$' && echo 1 || echo 0)" "$(head -1 "$ROWS")"

# 2. DEVICE PRESENT, APP DEAD -> the guard does not fire and writes nothing. The emitter still FAILs on the dead app,
#    which is what the suite exists to catch; this case is here so a future edit cannot make the guard answer for it.
: > "$ROWS"
alive() { return 1; }        # the app is dead
FAKE_STATE=device device_guard_rows "the typedef rows" T1 T2 T3; rc=$?
n=$(wc -l < "$ROWS" | tr -d ' ')
chk "an app dead on a live device does not fire the guard" "$([ "$rc" = 1 ] && [ "$n" = 0 ] && echo 1 || echo 0)" "rc=$rc wrote $n"
# COMMENTS DO NOT COUNT, which is the same rule the check in pb50 had to learn: the header explains the distinction in
# words, so the question is whether the CODE calls alive().
code=$(sed 's/#.*//' "$HERE/lib/device_guard.inc.sh")
chk "the guard never consults alive() - the transport is the question" "$(printf '%s' "$code" | grep -q '\balive\b' && echo 0 || echo 1)" "$(printf '%s' "$code" | grep -n '\balive\b' | head -2)"

# 3. ADB CANNOT ANSWER AT ALL -> the device is not there to ask, which is the same state as gone, and the row says so.
: > "$ROWS"
FAKE_STATE=broken PATH="$tmp/emptybin" device_guard_rows "the typedef rows" T1; rc=$?
n=$(wc -l < "$ROWS" | tr -d ' ')
chk "no adb at all reads as a device that is gone, not as an alive app" "$([ "$rc" = 0 ] && [ "$n" = 1 ] && echo 1 || echo 0)" "rc=$rc wrote $n"

printf 'device_guard_selftest: %d passed, %d failed\n' "$((total-fails))" "$fails"
[ "$fails" = 0 ]
