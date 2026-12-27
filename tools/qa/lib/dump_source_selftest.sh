#!/usr/bin/env bash
# dump_source_selftest.sh - a script asks for the file with DUMP_SOURCE=file instead of shadowing dump().
#
# WHY THIS EXISTS
#   Six scripts defined dump() { dump_to "$1"; } after sourcing lib/dump.inc.sh, which leaves the lib's body dead in them
#   and reds lib_shadow_check. DUMP_SOURCE=file is the same request without a second definition, so the lib's reader stays
#   the only one. This proves the knob is read, and the SABOTAGE arm proves the test can see it not being read.
# Run: bash tools/qa/lib/dump_source_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
LIB=$PWD
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

cat > "$OUT/harness.sh" <<'EOS2'
#!/usr/bin/env bash
set -u
LIB=$1; mode=${2:-stream}
cd "$LIB"
. ./dump.inc.sh
# THE FILE PATH IS A SPY. dump_to is what the knob should reach; the stream path is everything else in dump().
dump_to() { echo "dump_to $1" >> "$OUT/calls.txt"; : > "$OUT/$1.xml"; }
: > "$OUT/calls.txt"
case "$mode" in
  file)     DUMP_SOURCE=file dump probe >/dev/null 2>&1 ;;
  stream)   dump probe >/dev/null 2>&1 ;;
esac
EOS2

bash "$OUT/harness.sh" "$LIB" file
ok 'DUMP_SOURCE=file reaches dump_to' "$(grep -c 'dump_to probe' "$OUT/calls.txt")" '1'

bash "$OUT/harness.sh" "$LIB" stream
ok 'with no knob the lib reads the stream and never dump_to' "$(grep -c 'dump_to probe' "$OUT/calls.txt")" '0'

SABOTAGE_DUMP_SOURCE=1 bash "$OUT/harness.sh" "$LIB" file
ok 'SABOTAGE: with the knob off the same script reads the stream (this is the red)' \
   "$(grep -c 'dump_to probe' "$OUT/calls.txt")" '0'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
