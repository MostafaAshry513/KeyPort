#!/usr/bin/env bash
# Control for welcome.sh. The guard's whole value is that it can go red, so this proves both directions against
# fixture dumps with adb stubbed out: every marker it knows is recognised, a screen with no Welcome tab is not
# mistaken for one, and the close loop reports still-present only after it has actually tried the keys.
# Run: bash tools/qa/lib/welcome_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
FIXTURE=; KEYCOUNT=0; GONE=
adb() { case "$*" in
  *exec-out*) cat "$FIXTURE" ;;
  *keycombination*) KEYCOUNT=$((KEYCOUNT+1)); [ -n "$GONE" ] && FIXTURE=$GONE; return 0 ;;
  *) return 0 ;; esac; }
. ./welcome.sh
# THE STUB GOES AFTER THE SOURCE, NOT BEFORE IT. welcome.sh loads lib/dump.inc.sh itself now, so a stub installed before
# the source would be replaced by the real reader and every case below would be measuring it while claiming to measure the
# guard. This is the same trap grant_stop_selftest.sh hit with resn, one library over.
# THE READER IS STUBBED, NOT THE DEVICE. welcome_marker reads through dump_to() (lib/dump.inc.sh), so the fixture stands in
# for that one call and keeps its own case list: what this proves is the guard's three answers - a marker, no marker, and
# nothing was read - and not the reader's freshness check, which lib/dump_source_selftest.sh proves against a fake device.
# DUMP_FAIL makes the reader refuse exactly as the real one does, with its reason in DUMP_REASON.
dump_to() { # NAME : the library reader, stood in for at the one call the guard makes
  local f=${1:-welcome}
  if [ -n "${DUMP_FAIL:-}" ]; then DUMP_REASON=$DUMP_FAIL; return 1; fi
  cp "$FIXTURE" "$OUT/$f.xml" 2>/dev/null || : > "$OUT/$f.xml"
  return 0
}
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

mktmp() { local f; f=$(mktemp "$OUT/fix.XXXX"); printf '%s\n' "$1" > "$f"; printf '%s' "$f"; }
TAB=$(mktmp '<node content-desc="Close tab Welcome" bounds="[294,223][420,349]" />')
BTN=$(mktmp '<node text="Don'"'"'t show this again" bounds="[163,370][485,496]" />')
CPY=$(mktmp '<node text="Start typing, or:" bounds="[163,559][396,622]" />')
NONE=$(mktmp '<node text="Plain text   Ln 1, Col 1" bounds="[142,2263][1059,2326]" />')

FIXTURE=$TAB; m=$(welcome_marker); ok "tab strip marker is recognised" "$?" 0; ok "tab strip marker is named" "${m:+yes}" "yes"
FIXTURE=$BTN; m=$(welcome_marker); ok "panel button marker is recognised" "$?" 0
FIXTURE=$CPY; m=$(welcome_marker); ok "panel copy marker is recognised" "$?" 0
FIXTURE=$NONE; m=$(welcome_marker); ok "a screen with no Welcome tab is not a match" "$?" 1
ok "no-match prints no marker" "${m:-none}" "none"

# A READ THAT FAILED IS NOT "no Welcome tab". The reader refuses (dump_to returns 1 with DUMP_REASON set), and the guard has
# to turn that refusal into its third answer instead of into the one answer it exists to give.
DUMP_FAIL='the dump command failed (exit 1 after 2s, attempt 1 of 5): no output at all from uiautomator'
m=$(welcome_marker); ok "a refused read is its own answer, not a no-match" "$?" 2
ok "a refused read says so instead of naming a marker" "${m%%:*}" 'the dump was not written'
ok "a refused read carries the reader's own reason" "$(case "$m" in *"no output at all from uiautomator"*) echo yes;; *) echo no;; esac)" 'yes'
SABOTAGE=1; FIXTURE=/nonexistent; m=$(welcome_marker); ok "SABOTAGE: the refused read reads as a no-match again (the case above goes red)" "$?" 1
SABOTAGE=
KEYCOUNT=0; close_welcome_tab 2 >/dev/null; ok "closing over a refused read does not report the tab gone" "$?" 2
ok "closing over a refused read sends no keys" "$KEYCOUNT" 0
DUMP_FAIL=

FIXTURE=$NONE; KEYCOUNT=0; close_welcome_tab 3 >/dev/null; ok "closing an absent Welcome tab sends no keys" "$KEYCOUNT" 0
FIXTURE=$TAB; KEYCOUNT=0; close_welcome_tab 3 >/dev/null; ok "a tab that will not close is tried exactly 3 times" "$KEYCOUNT" 3
FIXTURE=$TAB; close_welcome_tab 3 >/dev/null; ok "a tab that will not close returns failure" "$?" 1
GONE=$NONE; FIXTURE=$TAB; KEYCOUNT=0; close_welcome_tab 3 >/dev/null; ok "a tab that closes after one key returns success" "$?" 0
ok "a tab that closes after one key sends one key" "$KEYCOUNT" 1
GONE=

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
