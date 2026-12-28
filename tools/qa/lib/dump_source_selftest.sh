#!/usr/bin/env bash
# dump_source_selftest.sh - one reader, two names, and the quiet one is the implementation.
#
# WHY THIS EXISTS, AND WHY IT NO LONGER STUBS WHAT IT MEASURES
#   Six scripts defined dump() { dump_to "$1"; } after sourcing lib/dump.inc.sh, which left the lib's body dead in them and
#   reds lib_shadow_check. The answer was a DUMP_SOURCE=file switch inside dump() that called dump_to - while dump_to was
#   written as `dump "$@" >/dev/null` underneath it. That is a mutual recursion with no base case, and it killed the
#   pairwise matrix job for six days: the first dump of every one of those six scripts recursed until the shell died of
#   stack exhaustion (exit 139, "Segmentation fault (core dumped)", no case and no verdict).
#
#   THIS FILE DID NOT CATCH IT, and that is the part worth keeping. It substituted dump_to with a spy and asserted that
#   dump called it once - which was true - so it proved the call and never asked what the real dump_to does. The cases
#   below drive the REAL reader through a fake adb, so the thing under test is not replaced by the thing measuring it.
# Run: bash tools/qa/lib/dump_source_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
LIB=$PWD
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

# A FAKE DEVICE, SO THE REAL READER CAN RUN. It answers the five calls dump_to makes and writes a hierarchy to the device
# path on `uiautomator dump`; every uiautomator call is counted, which is how a re-entry becomes visible.
mkdir -p "$OUT/bin"
cat > "$OUT/bin/adb" <<'EOS2'
#!/usr/bin/env bash
dev="$OUT/dev.xml"   # the device path in the arguments is /sdcard/u.xml; the fake keeps its bytes here
case "$*" in
  *"shell rm -f"*) exit 0 ;;
  *"shell date +%s"*) date +%s; exit 0 ;;
  *"shell uiautomator dump"*) echo "uiautomator" >> "$OUT/uiautomator.txt"; printf '<hierarchy rotation="0"><node text="probe"/></hierarchy>\n' > "$dev"; echo "UI hierchary dumped to: $dev"; exit 0 ;;
  *"shell test -s"*) [ -s "$dev" ]; exit $? ;;
  *"shell stat -c %Y"*) stat -c %Y "$dev"; exit 0 ;;
  *"exec-out cat"*) cat "$dev"; exit 0 ;;
  *) exit 0 ;;
esac
EOS2
chmod +x "$OUT/bin/adb"

run() { # <mode> : dump | dump_to
  : > "$OUT/uiautomator.txt"; rm -f "$OUT/probe.xml" "$OUT/stdout.txt"
  PATH="$OUT/bin:$PATH" DUMP_ADB="$OUT/bin/adb" OUT="$OUT" timeout 15 bash -c \
    '. ./dump.inc.sh; '"$1"' probe' > "$OUT/stdout.txt" 2>"$OUT/stderr.txt"
  echo $?
}

# 1. dump REACHES THE REAL READER AND PRINTS WHAT IT READ. The file exists, and stdout is that file.
rc=$(run dump)
ok 'dump returns 0 through the real reader' "$rc" '0'
ok 'dump wrote the file the reader read' "$(grep -c '<hierarchy' "$OUT/probe.xml" 2>/dev/null)" '1'
ok 'dump printed the file on stdout' "$(grep -c '<hierarchy' "$OUT/stdout.txt" 2>/dev/null)" '1'

# 2. THE CASE THAT WOULD HAVE CAUGHT THE SIX DAYS. dump_to called directly must return, not re-enter dump: one device dump,
#    exit 0, and nothing on stdout. A mutual recursion shows up here as a non-zero exit, a flood of uiautomator calls, or
#    both.
rc=$(run dump_to)
ok 'dump_to returns 0 and does not re-enter dump' "$rc" '0'
ok 'dump_to read the device once, so it did not recurse' "$(grep -c uiautomator "$OUT/uiautomator.txt" 2>/dev/null)" '1'
ok 'dump_to keeps its output quiet' "$(wc -c < "$OUT/stdout.txt" | tr -d ' ')" '0'

# 3. CONTROL: THE OLD SHAPE IS VISIBLE TO CASE 2. A dump_to written as `dump "$@" >/dev/null` under a dump that calls it
#    back must trip the same assertion - without this, case 2 is a sentence about a recursion nobody has seen it notice.
cat > "$OUT/old.sh" <<'EOS3'
dump() { dump_to "$@"; }
dump_to() { dump "$@" >/dev/null; }
EOS3
: > "$OUT/uiautomator.txt"
PATH="$OUT/bin:$PATH" OUT="$OUT" timeout 10 bash -c '. '"$OUT"'/old.sh; dump_to probe' >/dev/null 2>"$OUT/old-err.txt"
old_rc=$?
ok 'CONTROL: the old mutual recursion does not exit 0' "$([ "$old_rc" != 0 ] && echo yes || echo no)" 'yes'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
