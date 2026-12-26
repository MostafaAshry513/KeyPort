#!/usr/bin/env bash
# palette_rows_selftest.sh - a palette with no rows abstains, a palette with rows decides.
#
# WHY. The two r11a palette rows wrote FAIL on a build whose palette had zero rows (run 52011133547), which is a product
# verdict on a screen nobody could measure. The decision lives in lib/palette_rows.inc.sh and is driven here without a
# device: a stub log, five states, and PALETTE_ROWS_SABOTAGE=1 to show which case refuses the old answer.
set -u
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }
. "$(cd "$(dirname "$0")" && pwd)/lib/palette_rows.inc.sh"

# SABOTAGE=1 TURNS THE ABSTENTION OFF FOR THE WHOLE RUN, and the two rows=0 cases above then go red - which is the direction
# that matters. A case that passes with the decision removed was never measuring the decision.
if [ "${SABOTAGE:-0}" = 1 ]; then export PALETTE_ROWS_SABOTAGE=1; fi

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# THE PAYLOAD SITES ARE ONE LINE EACH ON PURPOSE. fixture_lint reads a site as the line that carries the device-shaped bytes
# and takes the nearest '# PAYLOAD' comment above it, allowing comment lines in between but no code - so a declaration above
# the first line of a backslash-continued printf is separated from the site by that printf itself, and the site reads as
# undeclared. One line per file keeps the declaration adjacent to the bytes it describes.
# PAYLOAD kind=synthetic assumption="the app writes one log line per palette keystroke as 'palette key code=<key> action=<n> mode=<MODE> rows=<n> index=<n>' and one per Enter as 'palette enter mode=<MODE> index=<n> of <n> row=<value> reason=<value>', which is what run 52011133547's log carries for ctrl+shift+g on an empty Git panel; this line is those two shapes and nothing else, because the counter reads the LAST 'palette key ... rows=N' line and the ordering is the whole of what it proves"
printf '%s\n' 'I/KeyPortLsp: op=status result=said id=x detail=y' 'I/KeyPortLsp: palette key code=66 action=0 mode=GIT rows=0 index=0' 'I/KeyPortLsp: palette enter mode=GIT index=0 of 0 row=<none> reason=no-row-at-index' > "$tmp/zero.log"
# PAYLOAD kind=synthetic assumption="the same two shapes with a non-zero count, and two keystrokes whose count moves from 3 to 4, which is the ordering the counter has to read: the app rewrites the palette rows as the filter narrows, so the last line is the one that describes the screen the row judged"
printf '%s\n' 'I/KeyPortLsp: palette key code=66 action=0 mode=GIT rows=3 index=0' 'I/KeyPortLsp: palette key code=66 action=0 mode=GIT rows=4 index=1' > "$tmp/rows.log"
# PAYLOAD kind=synthetic assumption="a window that carries no palette line at all, which is what a row whose chord never reached the palette looks like in the log; it is here to prove a missing line is read as never recorded rather than as a zero"
printf '%s\n' 'I/KeyPortLsp: nothing about a palette here' > "$tmp/none.log"

check 'the count is the LAST palette line, not the first' '[ "$(palette_rows_count "$tmp/rows.log" GIT)" = 4 ]'
check 'a zero-row palette reads as 0, not as empty' '[ "$(palette_rows_count "$tmp/zero.log" GIT)" = 0 ]'
check 'a window with no palette line reads as empty' '[ -z "$(palette_rows_count "$tmp/none.log" GIT)" ]'
check 'a log file that does not exist reads as empty' '[ -z "$(palette_rows_count "$tmp/absent.log" GIT)" ]'

check 'rows=0 is NO-SIGNAL naming the mode and the count' \
  'case "$(palette_verdict 0 pal0.xml GIT 1 0)" in nosignal:*"mode=GIT rows=0"*) true;; *) false;; esac'
check 'rows=0 never writes a FAIL verdict' \
  'case "$(palette_verdict 0 pal0.xml GIT 1 0)" in fail:*) false;; *) true;; esac'
check 'rows>0 with the subject present is ok' '[ "$(palette_verdict 4 pal0.xml GIT 1 1)" = ok ]'
check 'rows>0 with the subject absent is FAIL naming the count' \
  'case "$(palette_verdict 4 pal0.xml GIT 1 0)" in fail:*"4 row(s)"*) true;; *) false;; esac'
check 'no palette line at all is NO-SIGNAL' \
  'case "$(palette_verdict "" pal0.xml GIT 1 0)" in nosignal:*"never recorded"*) true;; *) false;; esac'
check 'a dump that was not written is NO-SIGNAL naming the dump' \
  'case "$(palette_verdict 4 pal0.xml GIT 0 0)" in nosignal:*"pal0.xml was not written"*) true;; *) false;; esac'

check 'no server folder is NO-SIGNAL naming the remote, not the row count' \
  'case "$(palette_verdict 0 pal0.xml GIT 1 0 0 "the SFTP browser never listed /home/qa/r11a")" in nosignal:*"/home/qa/r11a"*) true;; *) false;; esac'
check 'a missing server folder does not report rows=0 as the reason' \
  'case "$(palette_verdict 0 pal0.xml GIT 1 0 0 "the SFTP browser never listed /home/qa/r11a")" in *"mode=GIT rows=0"*) false;; *) true;; esac'
check 'a server folder that was opened leaves the row count to decide' \
  'case "$(palette_verdict 0 pal0.xml GIT 1 0 1 "")" in nosignal:*"mode=GIT rows=0"*) true;; *) false;; esac'

# SABOTAGE: the old answer for a zero-row palette, and the case above is what refuses it.
check 'SABOTAGE=1 turns rows=0 back into the FAIL it replaced' \
  'case "$(PALETTE_ROWS_SABOTAGE=1 palette_verdict 0 pal0.xml GIT 1 0)" in fail:*) true;; *) false;; esac'

echo "palette rows self-test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
