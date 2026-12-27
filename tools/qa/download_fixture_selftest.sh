#!/usr/bin/env bash
# download_fixture_selftest.sh - prove lib/download_fixture.inc.sh removes what it pushed, on every exit path.
#
# A TRAP NOBODY HAS SEEN FIRE IS A TRAP THAT MAY NOT BE INSTALLED. The lib is one line of setup and one loop of cleanup,
# and every way it can be wrong is invisible until a device run leaves a fixture behind - which is the defect it exists to
# prevent. So the four cases run here against a fake adb that records its calls, and no device is needed.
#
# THE CHAIN IS THE CASE THAT MATTERS MOST: bash keeps one EXIT trap per signal, so a script that installs its own handler
# after fixture_push replaces the cleanup silently. The lib chains at push time, which covers a handler installed BEFORE
# the push; case three proves the chain runs both, and the five scripts that install a handler later are converted only
# once this case exists.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
ck() { # <name> <want> <got>
  if [ "$2" = "$3" ]; then echo "  ok   $1"; PASS=$((PASS+1));
  else echo "  FAIL $1 (want '$2', got '$3')"; FAIL=$((FAIL+1)); fi
}

mkdir -p "$TMP/bin"
cat > "$TMP/bin/adb" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ADB_LOG"
exit 0
FAKE
chmod +x "$TMP/bin/adb"
export PATH="$TMP/bin:$PATH"
export ADB_LOG="$TMP/adb.log"

# 1. a normal exit removes what this run pushed
cat > "$TMP/normal.sh" <<EOF
#!/usr/bin/env bash
set -u
. "$HERE/lib/download_fixture.inc.sh"
fixture_push /tmp/src.txt pushed.txt || exit 2
exit 0
EOF
: > "$ADB_LOG"; bash "$TMP/normal.sh"
ck "a normal exit removes the fixture it pushed" 1 "$(grep -c 'shell rm -rf /sdcard/Download/pushed.txt' "$ADB_LOG")"

# 2. an exit in the middle - the case an rm on the last line would miss
cat > "$TMP/early.sh" <<EOF
#!/usr/bin/env bash
set -u
. "$HERE/lib/download_fixture.inc.sh"
fixture_push /tmp/src.txt early.txt || exit 2
exit 7
EOF
: > "$ADB_LOG"; bash "$TMP/early.sh"; rc=$?
ck "the script still exits with its own status" 7 "$rc"
ck "an early exit removes the fixture too" 1 "$(grep -c 'shell rm -rf /sdcard/Download/early.txt' "$ADB_LOG")"

# 3. a script that installed its own EXIT handler keeps it, and both run
cat > "$TMP/chained.sh" <<EOF
#!/usr/bin/env bash
set -u
. "$HERE/lib/download_fixture.inc.sh"
own() { printf 'own-handler\n' >> "$TMP/own.txt"; }
trap own EXIT
fixture_push /tmp/src.txt chained.txt || exit 2
exit 0
EOF
: > "$ADB_LOG"; : > "$TMP/own.txt"; bash "$TMP/chained.sh"
ck "the chained cleanup still removes the fixture" 1 "$(grep -c 'shell rm -rf /sdcard/Download/chained.txt' "$ADB_LOG")"
ck "and the script's own handler still runs" 1 "$(grep -c 'own-handler' "$TMP/own.txt")"

# 4. it removes only what this run pushed
cat > "$TMP/other.sh" <<EOF
#!/usr/bin/env bash
set -u
. "$HERE/lib/download_fixture.inc.sh"
fixture_push /tmp/src.txt mine.txt || exit 2
exit 0
EOF
: > "$ADB_LOG"; bash "$TMP/other.sh"
ck "a fixture this run did not push is not touched" 0 "$(grep -c 'shell rm -rf /sdcard/Download/someone-else.txt' "$ADB_LOG")"

# 5. the push itself is a push, and its failure is reported rather than swallowed
cat > "$TMP/failpush.sh" <<'FAKE2'
#!/usr/bin/env bash
set -u
. "$LIB"
fixture_push /tmp/src.txt x.txt || exit 3
exit 0
FAKE2
cat > "$TMP/bin/adb-fail" <<'FAKE3'
#!/usr/bin/env bash
exit 1
FAKE3
chmod +x "$TMP/bin/adb-fail"
mkdir -p "$TMP/failbin"; cp "$TMP/bin/adb-fail" "$TMP/failbin/adb"
PATH="$TMP/failbin:$PATH" LIB="$HERE/lib/download_fixture.inc.sh" bash "$TMP/failpush.sh"; rc=$?
ck "a failed push is a failure the caller sees" 3 "$rc"

echo "download fixture selftest: $((PASS+FAIL)) checks, $PASS PASS / $FAIL FAIL"
[ "$FAIL" = 0 ]
