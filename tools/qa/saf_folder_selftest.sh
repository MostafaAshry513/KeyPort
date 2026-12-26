#!/usr/bin/env bash
# saf_folder_selftest.sh - the folder grant reads the path the picker returned, and refuses a different one.
#
# WHAT THIS PROVES, AND WHY EACH CASE IS HERE. lib/saf_folder.inc.sh replaced an assumed tap with a read of the app's own
# 'folder.picker return result=path:' line. A guard that only ever runs against a correct device proves nothing: on a
# correct device the old tap-and-hope passed too. So every case below is a device that ANSWERS, and the answers are the
# ones the device gave on 2026-12-26 - a tree granted (kp_saf_split) that was not the one the run needed (kpproj).
#
# THE SABOTAGE CASE IS THE POINT OF THE FILE. SAF_FOLDER_SABOTAGE=1 makes the path comparison accept any path, and this
# script then requires the refusing case to go red. If it still passes with the comparison gone, the case was passing on
# something else and the check was never the thing refusing.
#
# No device, no adb: `adb`, `dump_to` and `text_attrs_center` are stubs here, and every stub is the smallest one that can
# answer the question the helper asks it. The adb stub APPENDS the app's return line when a tap is sent, because that is
# the order on a device - the line appears after the tap, never before it - and a stub that pre-loaded it would let an
# earlier line answer for a later grant, which is the defect case 3 exists to catch.
set -u
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { # name <status|command>
  # A STATUS OR A COMMAND, because both spellings read correctly at a call site: a case that passes its own status passes
  # 0, and a case that passes a test passes a string. A number is the status.
  local ok=1
  case "$2" in
    ''|*[!0-9]*) if eval "$2" >/dev/null 2>&1; then ok=0; fi ;;
    *) if [ "$2" = 0 ]; then ok=0; fi ;;
  esac
  if [ "$ok" = 0 ]; then pass=$((pass+1)); printf '  ok   %s\n' "$1"
  else fail=$((fail+1)); printf '  FAIL %s\n' "$1"; fi
}
mkdir -p "$tmp/bin"
# PAYLOAD kind=synthetic assumption="a fake adb that records its argv, answers logcat from LOG and appends the return line when a tap is sent; no device and nothing the product wrote"
cat > "$tmp/bin/adb" <<'EOS'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ADB_LOG"
case "$*" in
  *"logcat -d -s KeyPort"*) [ -n "${LOG:-}" ] && cat "$LOG"; exit 0 ;;
  *"input tap"*) if [ -n "${CANNED_RETURN:-}" ] && [ -n "${LOG:-}" ]; then
                   printf '12-26 15:37:35.488  1234  1234 I KeyPort : folder.picker return result=path:%s\n' "$CANNED_RETURN" >> "$LOG"
                 fi; exit 0 ;;
  *) exit 0 ;;
esac
EOS
chmod +x "$tmp/bin/adb"
PATH="$tmp/bin:$PATH"; export PATH
ADB_LOG="$tmp/adb.log"; export ADB_LOG
LOG=""; export LOG CANNED_RETURN
export OUT="$tmp/out"; mkdir -p "$OUT"
sleep() { :; }        # the helper's settle waits are wall time, not a fact under test
# SABOTAGE=1 TURNS THE GUARD OFF FOR THE WHOLE RUN, and the run must then go RED on the refusing case. That is the direction
# that matters: a case that passes with the comparison removed was never measuring the comparison.
if [ "${SABOTAGE:-0}" = 1 ]; then export SAF_FOLDER_SABOTAGE=1; fi
. "$(cd "$(dirname "$0")" && pwd)/lib/saf_folder.inc.sh"   # the resolvable form: source_path_check.py can read it, and a $here build is debt
# PAYLOAD kind=synthetic assumption="the stub dump's empty screen: a hierarchy with no node, used only when a case set no CANNED_XML"
dump_to() { printf '%s' "${CANNED_XML:-<hierarchy></hierarchy>}" > "$OUT/$1.xml"; return 0; }
dump_reason() { printf 'the stub dump failed'; }

line() { printf '12-26 15:37:35.488  1234  1234 I KeyPort : folder.picker return result=path:%s\n' "$1"; }

# ---- 1. the tree the run needed: the grant succeeds and carries the app's own line ------------------------------------
printf '%s\n' "$(line primary:Documents/kpproj)" > "$tmp/right.log"
LOG="$tmp/right.log"; saf_read_back kpproj 0; rc=$?
check "the path the run needs is accepted" "$rc"
check "and SAF_RET is the app's line verbatim" '[ "$SAF_RET" = "12-26 15:37:35.488  1234  1234 I KeyPort : folder.picker return result=path:primary:Documents/kpproj" ]'

# ---- 2. the tree the device actually granted, on 2026-12-26, three times: refused, and the refusal names it -----------
printf '%s\n' "$(line primary:Download/kp_saf_split)" > "$tmp/wrong.log"
LOG="$tmp/wrong.log"; saf_read_back kpproj 0; rc=$?
check "a different granted folder is refused" '[ "$rc" = 1 ]'
case "$SAF_WHY" in
  *"primary:Download/kp_saf_split"*) check "and the reason names the path that came back" 0 ;;
  *) check "and the reason names the path that came back (got: ${SAF_WHY:-empty})" 1 ;;
esac

# ---- 3. a result line from BEFORE this tap cannot answer for it -------------------------------------------------------
LOG="$tmp/right.log"; saf_read_back kpproj 1; rc=$?
check "an earlier open's line does not answer a later grant" '[ "$rc" = 1 ]'

# ---- 4. the picker answered cancel: a different fact from no answer, and named -----------------------------------------
printf '%s\n' '12-26 15:37:35.488  1234  1234 I KeyPort : folder.picker return result=cancel' > "$tmp/cancel.log"
LOG="$tmp/cancel.log"; saf_read_back kpproj 0; rc=$?
check "a cancelled picker is refused" '[ "$rc" = 1 ]'
case "$SAF_WHY" in
  *"result=cancel"*) check "and the reason names the cancel line" 0 ;;
  *) check "and the reason names the cancel line (got: ${SAF_WHY:-empty})" 1 ;;
esac

# ---- 5. no answer at all -----------------------------------------------------------------------------------------------
: > "$tmp/empty.log"
LOG="$tmp/empty.log"; saf_read_back kpproj 0; rc=$?
check "a picker that logged no return is refused" '[ "$rc" = 1 ]'

# ---- 6. a log that could not be read is not a reading of zero, and does not crash the helper ---------------------------
LOG="$tmp/empty.log"; saf_read_back "" 0; rc=$?
check "a grant with no folder named is refused" '[ "$rc" = 1 ]'

# ---- 7. the whole grant, with the device's own wrong answer, arriving after the tap ------------------------------------
# THE DEVICE'S OWN BOUNDS FROM 2026-12-26: the bar is [37,891][2363,1017], Documents [2023,828][2210,879] and clear of
# it, Download [188,977][352,1028] and entirely under it. The readers are the real ones, so a screen that put a row under
# the bar would be refused here for the same reason it is refused on the device.
# PAYLOAD kind=synthetic assumption="a dump carrying the device's own bounds from 2026-12-26: bar [37,891][2363,1017], Documents [2023,828][2210,879], Download [188,977][352,1028]; invented here, not produced by a run"
CANNED_XML='<hierarchy package="com.google.android.documentsui"><node text="Documents" bounds="[2023,828][2210,879]"/><node text="kpproj" bounds="[300,300][900,380]"/><node text="Download" bounds="[188,977][352,1028]"/><node text="USE THIS FOLDER" bounds="[37,891][2363,1017]"/></hierarchy>'
export CANNED_XML
: > "$tmp/grant.log"
LOG="$tmp/grant.log"; CANNED_RETURN="primary:Download/kp_saf_split"; saf_open_folder kpproj t7; rc=$?
check "saf_open_folder refuses the wrong tree end to end" '[ "$rc" = 1 ]'
case "$SAF_WHY" in
  *"primary:Download/kp_saf_split"*) check "and the end-to-end refusal names the path" 0 ;;
  *) check "and the end-to-end refusal names the path (got: ${SAF_WHY:-empty})" 1 ;;
esac
check "and the picker's remembered state was cleared before the chord" 'grep -q "pm clear com.google.android.documentsui" "$ADB_LOG"'

# ---- 8. the same grant with the answer the run needed: accepted ---------------------------------------------------------
: > "$tmp/grant2.log"
LOG="$tmp/grant2.log"; CANNED_RETURN="primary:Documents/kpproj"; saf_open_folder kpproj t8; rc=$?
check "saf_open_folder accepts the tree it asked for" "$rc"
check "and SAF_RET is that line" 'case "$SAF_RET" in *"primary:Documents/kpproj") true ;; *) false ;; esac'

# ---- 9. SABOTAGE: with the comparison removed, case 2's answer is accepted - so case 2 is the comparison refusing ------
SAF_FOLDER_SABOTAGE=1; LOG="$tmp/wrong.log"; saf_read_back kpproj 0; rc=$?
check "with the comparison removed the wrong tree is accepted (SABOTAGE=1 proves case 2 is the guard)" "$rc"

# ---- 10. THE BAR IS ON TOP OF THE LIST: a row under it is not tapped, and the refusal says why --------------------------
ADB_LOG="$tmp/adb2.log"; : > "$ADB_LOG"
# PAYLOAD kind=synthetic assumption="one row entirely under the bar, invented so the guard has something to refuse: Download [188,977][352,1028] against a bar at [37,891][2363,1017]"
CANNED_XML='<hierarchy package="com.google.android.documentsui"><node text="Download" bounds="[188,977][352,1028]"/><node text="USE THIS FOLDER" bounds="[37,891][2363,1017]"/></hierarchy>'
export CANNED_XML
saf_row_tap t10 '^Download$' 2; rc=$?
check "a row entirely under the bar is not tapped" '[ "$rc" = 1 ]'
check "and no tap was sent for it" '! grep -q "input tap" "$ADB_LOG"'
check "and the list was scrolled instead" 'grep -q "input swipe" "$ADB_LOG"'
case "$SAF_TAPWHY" in
  *"under the USE THIS FOLDER bar"*) check "and the reason names the bar and the row's y" 0 ;;
  *) check "and the reason names the bar and the row's y (got: ${SAF_TAPWHY:-empty})" 1 ;;
esac

# ---- 11. a row clear of the bar is tapped ------------------------------------------------------------------------------
ADB_LOG="$tmp/adb3.log"; : > "$ADB_LOG"
# PAYLOAD kind=synthetic assumption="the same screen with only the row clear of the bar, invented so the guard has something to tap: Documents [2023,828][2210,879]"
CANNED_XML='<hierarchy package="com.google.android.documentsui"><node text="Documents" bounds="[2023,828][2210,879]"/><node text="USE THIS FOLDER" bounds="[37,891][2363,1017]"/></hierarchy>'
export CANNED_XML
saf_row_tap t11 '^Documents$' 2; rc=$?
check "a row above the bar is tapped" '[ "$rc" = 0 ]'
check "and the tap is at that row's own centre" 'grep -q "input tap 2116 853" "$ADB_LOG"'

printf 'saf folder self-test: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
