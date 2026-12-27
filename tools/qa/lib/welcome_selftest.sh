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

# A DUMP THAT WAS NEVER WRITTEN IS NOT "no Welcome tab". FIXTURE=/nonexistent makes the stub's cat fail, so the guard's own
# file is created empty - the exact shape of a failed `adb exec-out cat`, and the shape that used to arrive at every caller
# as the one answer this guard exists to give.
FIXTURE=/nonexistent; m=$(welcome_marker); ok "an unread dump is its own answer, not a no-match" "$?" 2
ok "an unread dump says so instead of naming a marker" "$m" 'the dump was not written'
SABOTAGE=1; FIXTURE=/nonexistent; m=$(welcome_marker); ok "SABOTAGE: the unread dump reads as a no-match again (the refusing case above goes red)" "$?" 1
SABOTAGE=
FIXTURE=/nonexistent; KEYCOUNT=0; close_welcome_tab 2 >/dev/null; ok "closing over an unread dump does not report the tab gone" "$?" 2
ok "closing over an unread dump sends no keys" "$KEYCOUNT" 0

FIXTURE=$NONE; KEYCOUNT=0; close_welcome_tab 3 >/dev/null; ok "closing an absent Welcome tab sends no keys" "$KEYCOUNT" 0
FIXTURE=$TAB; KEYCOUNT=0; close_welcome_tab 3 >/dev/null; ok "a tab that will not close is tried exactly 3 times" "$KEYCOUNT" 3
FIXTURE=$TAB; close_welcome_tab 3 >/dev/null; ok "a tab that will not close returns failure" "$?" 1
GONE=$NONE; FIXTURE=$TAB; KEYCOUNT=0; close_welcome_tab 3 >/dev/null; ok "a tab that closes after one key returns success" "$?" 0
ok "a tab that closes after one key sends one key" "$KEYCOUNT" 1
GONE=

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
