#!/usr/bin/env bash
# ACCEPT-IME-FILE's counter, without a device.
#
# The row reads the committed member lines out of the saved sp.py with three `adb shell grep -c` calls.
# `adb shell a b c` does NOT keep argv: adb joins the words after `shell` with spaces and the DEVICE shell
# parses that string. The pattern was quoted for the host shell only, so the device received
#   grep -c ^A\.mro()$ /sdcard/...
# and sh died on '(' - grep printed nothing, G1..G3 came back empty, total read 0 and the cell reported FAIL
# over a saved file that held the six committed lines (run ci3-6bb9, product 6bb9f629b: the cell reads
# `A.mro()= A.one()= A.two()= total=0` while accept-ime-file.txt holds A.mro() and A.one()).
#
# This test drives the script's OWN counter line through an adb that joins argv the way the real one does and
# hands the result to sh, against the saved sp.py the report archived: 4 A.mro() + 2 A.one() committed lines
# (3+2 in the tail-14 the cell cites plus the IME-MID commit at Ln 16 outside the window) and the junk the
# row deliberately leaves behind (a., A., A.on). want: 6 counted, no junk counted.
# Usage: bash tools/qa/ime_file_count_selftest.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/completion_ime_rows.sh}
SABOTAGE=${SABOTAGE:-0}

root=$(mktemp -d) || exit 2
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/bin"

# the real adb joins the words after `shell` with spaces; the device shell parses the joined string
cat > "$root/bin/adb" <<'SH'
#!/bin/sh
[ "$1" = shell ] || exit 1
shift
exec sh -c "$*"
SH
chmod +x "$root/bin/adb"

# the saved sp.py as the report's archive has it: committed member lines plus the untouched junk lines
cat > "$root/sp.py" <<'PY'
a.
A.
A.on
A.mro()
A.one()
A.mro()
A.one()
A.mro()
A.mro()
PY

counter=$(grep -m1 '^G1=\$(adb shell ' "$SRC" | cut -d: -f2-)
if [ -z "$counter" ]; then
  echo "FAIL: the G1/G2/G3 counter line is not in $SRC"
  exit 2
fi
counter=${counter//\/sdcard\/Documents\/kpproj\/sp.py/$root/sp.py}
printf '%s\n' "$counter" > "$root/counter.sh"

got=$(PATH="$root/bin:$PATH" bash -c '. "$1"; NM=$(( ${G1:-0} + ${G2:-0} + ${G3:-0} )); printf "%s|%s|%s|%s\n" "${G1:-}" "${G2:-}" "${G3:-}" "$NM"' _ "$root/counter.sh")

want="4|2|0|6"
if [ "$SABOTAGE" = 1 ]; then want="4|2|0|7"; fi
if [ "$got" = "$want" ]; then
  echo "PASS ime file count: got $got (want $want)"
  exit 0
fi
echo "FAIL ime file count: want $want got $got"
exit 1
