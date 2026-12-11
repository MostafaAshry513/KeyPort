#!/usr/bin/env bash
# type_verified_selftest.sh - prove the typing helper's four worlds, with a fake fixture instead of a device.
#
# WHY THIS EXISTS
#   lib/type_verified.inc.sh exists because `adb shell input text` loses characters under a full gate: 184 of 200 in caret's
#   F08-RUN, the leading "e" of "echo first" in pty's PTY0b, and neither lost a character when the same fixture ran alone.
#   The helper's whole value is that its verdict can go the other way, so its four worlds are driven here on every push:
#   the text arrives on the first pass, it arrives on the third, it never arrives, and a partial delivery is completed
#   without being doubled. The last one is the defect the helper exists to prevent, and a blind retry would produce it.
#
# WHAT IT DOES NOT DO
#   It does not touch a device and it does not prove anything about adb. The fake fixture is a file: TV_SEND appends to it
#   and TV_READER prints it, so what is being tested is the decision, not the transport. The transport is proved by a run.
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/type_verified.inc.sh"

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
buf="$tmp/buf"
: > "$buf"
bad=0
ok()  { echo "  ok   $1"; }
nok() { echo "  FAIL $1"; bad=1; }

TV_SETTLE=0; TV_REREAD=0
TV_READER="cat '$buf'"
TV_SEND="cat >> '$buf' <<'EOB'
\$TV_MISSING
EOB"
# The fake sender reads the suffix from TV_MISSING, the same value the helper hands its sender in $1.
fake_send() { printf '%s' "$1" >> "$buf"; }
TV_SEND='fake_send "$1"'

# Case 1: the text arrives on the first pass.
: > "$buf"; TV_MAX=3
tv_type "hello world"; rc=$?
# SABOTAGE=1 makes this case's condition false, so mutation_harness.py can prove the file is able to fail.
[ "${SABOTAGE:-0}" != 1 ] && [ "$rc" = 0 ] && ok "case 1: text that arrives at once returns 0" || nok "case 1: returned $rc ($TV_WHY)"
[ "$TV_ATTEMPT" = 1 ] && ok "case 1: it arrived on attempt 1" || nok "case 1: TV_ATTEMPT is $TV_ATTEMPT, not 1"
[ "$(cat "$buf")" = "hello world" ] && ok "case 1: the fixture holds exactly what was sent" || nok "case 1: the fixture holds '$(cat "$buf")'"

# Case 2: the text arrives on the third pass. The sender drops the first two sends, which is the shape a busy host produces.
: > "$buf"; TV_MAX=3; drops=2
dropping_send() { if [ "$drops" -gt 0 ]; then drops=$((drops-1)); return 0; fi; printf '%s' "$1" >> "$buf"; }
TV_SEND='dropping_send "$1"'
tv_type "second time"; rc=$?
[ "$rc" = 0 ] && ok "case 2: text that arrives on the third pass returns 0" || nok "case 2: returned $rc ($TV_WHY)"
[ "$TV_ATTEMPT" = 3 ] && ok "case 2: the attempt count is 3, which is what the cell reports" || nok "case 2: TV_ATTEMPT is $TV_ATTEMPT, not 3"

# Case 3: it never arrives. Bounded, and it says so rather than returning success on a fixture it never filled.
: > "$buf"; TV_MAX=3
TV_SEND='true'
tv_type "never lands"; rc=$?
[ "$rc" = 2 ] && ok "case 3: text that never arrives returns 2" || nok "case 3: returned $rc"
[ "$TV_ATTEMPT" = 3 ] && ok "case 3: it stopped at the bound (3)" || nok "case 3: TV_ATTEMPT is $TV_ATTEMPT"
case "$TV_WHY" in *"never arrived"*) ok "case 3: TV_WHY names the injection" ;; *) nok "case 3: TV_WHY reads '$TV_WHY'" ;; esac

# Case 4: a partial delivery. The first send lands "abc", the second lands the rest. The helper must send only "def" and the
# buffer must end as "abcdef" - not "abcabcdef" and not "abcdefdef".
: > "$buf"; TV_MAX=3; sends=0
partial_send() { sends=$((sends+1)); if [ "$sends" = 1 ]; then printf 'abc' >> "$buf"; else printf '%s' "$1" >> "$buf"; fi; }
TV_SEND='partial_send "$1"'
tv_type "abcdef"; rc=$?
[ "$rc" = 0 ] && ok "case 4: a partial delivery completes and returns 0" || nok "case 4: returned $rc ($TV_WHY)"
[ "$(cat "$buf")" = "abcdef" ] && ok "case 4: the buffer is 'abcdef' - the retry sent only the missing suffix" || nok "case 4: the buffer is '$(cat "$buf")', so a retry doubled it"

# Case 5: the fixture holds something the caller did not type. Sending more would build on a state the helper did not make,
# so it refuses instead of typing into it.
: > "$buf"; printf 'somebody elses text' >> "$buf"; TV_MAX=3
TV_SEND='fake_send "$1"'
tv_type "abcdef"; rc=$?
[ "$rc" = 2 ] && ok "case 5: a fixture holding foreign text returns 2" || nok "case 5: returned $rc"
case "$TV_WHY" in *"did not type"*) ok "case 5: TV_WHY says the text was not the caller's" ;; *) nok "case 5: TV_WHY reads '$TV_WHY'" ;; esac
[ "$(cat "$buf")" = "somebody elses text" ] && ok "case 5: nothing was typed into it" || nok "case 5: the fixture was written to"

# Case 6: a reading that is still moving is not a reason to send again. The fixture models a slow delivery: a send only
# records what is in flight, and each read moves a chunk of it into the buffer. The text is complete by the second read of
# the first pass, so a correct helper returns 0 after exactly one send.
: > "$buf"; : > "$tmp/pending"; TV_MAX=3; sends=0
slow_send() { sends=$((sends+1)); printf '%s' "$1" > "$tmp/pending"; }
slow_read() { p=$(cat "$tmp/pending")
              if [ -n "$p" ]; then chunk=${p:0:3}; printf '%s' "$chunk" >> "$buf"
                 printf '%s' "${p:3}" > "$tmp/pending"; fi
              cat "$buf"; }
TV_SEND='slow_send "$1"'
TV_READER='slow_read'
tv_type "abcdef"; rc=$?
[ "$rc" = 0 ] && ok "case 6: text still arriving on the second read completes without another send" || nok "case 6: returned $rc ($TV_WHY)"
[ "$sends" = 1 ] && ok "case 6: exactly one send was made" || nok "case 6: $sends sends were made, so a moving reading triggered another type"
[ "$(cat "$buf")" = "abcdef" ] && ok "case 6: the buffer is 'abcdef', sent once" || nok "case 6: the buffer is '$(cat "$buf")'"

if [ "$bad" = 0 ]; then echo "type_verified_selftest: all cases behaved"; exit 0; fi
echo "type_verified_selftest: see the FAIL lines above; the typing helper does not separate arrival from a partial delivery"
exit 1
