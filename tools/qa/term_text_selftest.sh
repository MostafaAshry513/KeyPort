#!/usr/bin/env bash
# Self-test for the terminal-text row verdicts. No emulator, no APK.
# Usage: term_text_selftest.sh
#
# The rows in term_text_rows.sh end in tt0_ok..tt5_ok, and the run's verdict in tt_bad. This feeds them four evidence
# sets:
#
#   node present   what the fixed build produces: the visible text holds the markers the rows typed -> every row passes
#   node absent    what tools/qa/mutations/terminal-text-off.patch produces: the pane has no node, so the text is
#                  empty -> every text row fails, and the two route rows (TXT-OPEN, TXT-ROUTE) still pass, which is what
#                  makes a red text row attributable to the node rather than to a terminal that never opened
#   stale/dup      the near misses: the marker printed twice, three outputs out of order, a screen that still holds
#                  the marker after 'clear', one public key instead of two
#   scrollback     the node returning the whole transcript instead of the visible region: the oldest line is still
#                  there and the node is transcript-sized -> TXT5 fails
#
# plus tt_bad on results files built here, because the accounting that decides a control run is green is the one
# thing no device run can test.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ADB=false TT_PREDICATES_ONLY=1 . "$HERE/term_text_rows.sh"
N=0; BAD=0
chk() { # name expected actual
  N=$((N+1)); local r=PASS; [ "$2" = "$3" ] || { r=FAIL; BAD=$((BAD+1)); }
  printf '%-58s expect %s got %s  %s\n' "$1" "$2" "$3" "$r"
}

# A screen as the node returns it, one line per row.
# PAYLOAD kind=synthetic assumption="the device draws one command per line as the echoed command then its output, and redraws the bare marker 'keyport$' after each one with no space after it and nothing after it when idle (run 48962848476's PTY0b.xml)"
SCREEN=$'keyport$ echo TXT1OK1\nTXT1OK1\nkeyport$ echo TXT2A\nTXT2A\nkeyport$ echo TXT2B\nTXT2B\nkeyport$ echo TXT2C\nTXT2C\nkeyport$ '
# PAYLOAD kind=synthetic assumption="three commands print in the order they were typed, which is the order a reader that only counts occurrences must also see"
ORDERED=$'keyport$ echo TXT2A\nTXT2A\nkeyport$ echo TXT2B\nTXT2B\nkeyport$ echo TXT2C\nTXT2C\nkeyport$ '
# PAYLOAD kind=synthetic assumption="the same three outputs arrive in reverse order, the screen a reader that counts occurrences without reading order would wrongly pass"
UNORDERED=$'keyport$ echo TXT2C\nTXT2C\nkeyport$ echo TXT2B\nTXT2B\nkeyport$ echo TXT2A\nTXT2A\nkeyport$ '
# PAYLOAD kind=synthetic assumption="a cleared pane is the bare marker with nothing after it, and the case is the transition from a marker to a bare prompt rather than an absence: the row's own negative case is the empty screen that never held a marker (tt3_ok's non-empty check), so this payload must be the screen that did hold one"
CLEARED=$'keyport$ '
# PAYLOAD kind=synthetic assumption="one command and its output with the prompt redrawn is the smallest screen on which a marker from an earlier command is still visible"
STALE=$'keyport$ echo TXT3MARK\nTXT3MARK\nkeyport$ '
# The key row counts 'Public key (copied)', the header line, not 'ssh-rsa': two prints overflow a 24-row
# screen and the first print's prefix scrolls away (run 47713520357), so the fixtures carry one header per print.
# PAYLOAD kind=synthetic assumption="two prints of the public key overflow a 24-row screen and the first print's prefix scrolls away (run 47713520357), so each print carries its own header line and the row counts headers rather than keys; the 24-row screen height comes from the pane's own height, not from a capture"
KEYTWICE=$'keyport$ key\nPublic key (copied). Append it to ~/.ssh/authorized_keys on the server:\nssh-rsa AAAAB3Nza test\nkeyport$ key\nPublic key (copied). Append it to ~/.ssh/authorized_keys on the server:\nssh-rsa AAAAB3Nza test\nkeyport$ '
# PAYLOAD kind=synthetic assumption="one print of the public key fits the screen and appears once, the shape the key row counts when nothing has scrolled; the 24-row screen height comes from the pane's own height, not from a capture"
KEYONCE=$'keyport$ key\nPublic key (copied). Append it to ~/.ssh/authorized_keys on the server:\nssh-rsa AAAAB3Nza test\nkeyport$ '
# The screen as the node returns it: each line as the row typed it, then as the shell printed it. The echo matters to
# the counts - TXT5's newest-line check needs two occurrences because the marker appears in the command as well.
# PAYLOAD kind=synthetic assumption="the screen holds the last 24 commands and their outputs, 178..200, because a terminal keeps a screen rather than a scrollback - the number comes from the pane's own height, not from a capture"
VISIBLE=$(python3 -c "print('\n'.join('keyport$ echo L%03d\nL%03d' % (i, i) for i in range(178,201)))")
# PAYLOAD kind=synthetic assumption="the scrollback holds every line L001..L200, so a reader that reads the transcript instead of the screen finds a line the screen has already lost"
TRANSCRIPT=$(python3 -c "print('\n'.join('L%03d' % i for i in range(1,201)))")

echo "== node present: every row must pass =="
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_TT=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_TT=9; fi
chk "TXT0 the node carries the row's marker"      "$WANT_TT" "$(tt0_ok "$SCREEN" TXT1OK1)"
chk "TXT0 text but not this row's marker"        0 "$(tt0_ok "$SCREEN" TXT0OK9)"
# PAYLOAD kind=synthetic assumption="a marker that was only echoed and never printed is one line holding 'keyport$ echo TXT0OK9' with no output under it, the shape a shell that never ran the command leaves"
chk "TXT0 the marker only echoed, never printed" 0 "$(tt0_ok "$'keyport$ echo TXT0OK9'" TXT0OK9)"
chk "TXT1 the marker appears as exactly one line" 1 "$(tt1_ok "$SCREEN" TXT1OK1)"
chk "TXT2 three outputs, once each, in order"    1 "$(tt2_ok "$ORDERED" TXT2A TXT2B TXT2C)"
chk "TXT3 clear: marker gone, prompt left"       1 "$(tt3_ok "$CLEARED" TXT3MARK)"
chk "TXT4 one print in the dump taken for it"     1 "$(tt4_ok "$KEYONCE")"
chk "TXT5 visible region, not the transcript"    1 "$(tt5_ok "$VISIBLE" L200 L001)"

echo "== node absent (tools/qa/mutations/terminal-text-off.patch): every text row must fail =="
chk "TXT0 no text on the node"                   0 "$(tt0_ok "" TXT0OK9)"
chk "TXT1 nothing to count"                      0 "$(tt1_ok "" TXT1OK1)"
chk "TXT2 nothing to order"                      0 "$(tt2_ok "" TXT2A TXT2B TXT2C)"
chk "TXT3 an empty screen is not a cleared one"  0 "$(tt3_ok "" TXT3MARK)"
chk "TXT4 no key on screen"                      0 "$(tt4_ok "")"
chk "TXT5 no last line"                          0 "$(tt5_ok "" L200 L001)"

echo "== near misses =="
chk "TXT1 the marker printed twice"              0 "$(tt1_ok "$SCREEN"$'\nTXT1OK1' TXT1OK1)"
chk "TXT1 the marker never printed"              0 "$(tt1_ok "$SCREEN" TT9OK9)"
chk "TXT2 outputs in the wrong order"            0 "$(tt2_ok "$UNORDERED" TXT2A TXT2B TXT2C)"
chk "TXT2 one output missing"                    0 "$(tt2_ok "$ORDERED" TXT2A TT2Z TXT2C)"
chk "TXT3 the marker still on screen"            0 "$(tt3_ok "$STALE" TXT3MARK)"
chk "TXT3 an unknown-command message"            0 "$(tt3_ok "$CLEARED"$'\nsh: foo: not found' TXT3MARK)"
chk "TXT4 two prints in one dump (no clear)"     0 "$(tt4_ok "$KEYTWICE")"
chk "TXT4 three keys printed"                     0 "$(tt4_ok "$KEYTWICE"$'\nPublic key (copied). Append it')"
chk "TXT4 the shell answered as a shell"         1 "$(tt4_live "$KEYTWICE")"
chk "TXT4 a dead session answers as the toy"     0 "$(tt4_live "$KEYTWICE"$'\nUnknown command: key. Type help.')"
chk "TXT5 the whole transcript, not the screen"  0 "$(tt5_ok "$TRANSCRIPT" L200 L001)"
chk "TXT5 screen-sized but the old line is there" 0 "$(tt5_ok "$(printf '%s\n' "$VISIBLE" L001)" L200 L001)"
# PAYLOAD kind=synthetic assumption="the newest output line is glued to the next prompt on one line ('L200  keyport$'), which is how the device renders a prompt appended to a line that did not end in a newline"
chk "TXT5 the newest line glued to the next prompt" 1 "$(tt5_ok "$(printf '%s\n' "$VISIBLE" | sed 's/^L200$/L200  keyport$/')" L200 L001)"
chk "TXT5 the oldest line glued onto another line" 0 "$(tt5_ok "$(printf '%s\n' "$VISIBLE" | sed '1s/$/ L001/')" L200 L001)"

echo "== the run's own accounting (tt_bad) =="
T=$(mktemp -d)
row() { printf '| %s | what it proves | %s | evidence |\n' "$1" "$2" >> "$T/$3"; }
mkfix() { # file  verdict for the text rows
  : > "$T/$1"
  row TXT-OPEN PASS "$1"; row TXT-ROUTE PASS "$1"
  for r in TXT0 TXT1 TXT2 TXT3 TXT4 TXT5; do row "$r" "$2" "$1"; done
}
mkfix fixok.md PASS
chk "a fix run with every row green is green"    0 "$(tt_bad "$T/fixok.md" fix 2>/dev/null | tail -1)"
mkfix fixred.md PASS
row TXT4 FAIL fixred.md
chk "a fix run with one row red is red"          1 "$(tt_bad "$T/fixred.md" fix 2>/dev/null | tail -1)"
mkfix notext.md FAIL
chk "a control run whose text rows went red is green" 0 "$(tt_bad "$T/notext.md" notext 2>/dev/null | tail -1)"
mkfix notextpass.md FAIL
row TXT3 PASS notextpass.md
chk "a control run where a text row passed is red" 1 "$(tt_bad "$T/notextpass.md" notext 2>/dev/null | tail -1)"
mkfix notextroute.md FAIL
row TXT-ROUTE FAIL notextroute.md
chk "a control run whose route broke is red"     1 "$(tt_bad "$T/notextroute.md" notext 2>/dev/null | tail -1)"
rm -rf "$T"

echo "== a row that measured nothing is invalid, not green =="
TM=$(mktemp -d)
row()  { printf '| %s | what it proves | %s | evidence |\n' "$1" "$2" >> "$3"; }
rowm() { printf '| %s | what it proves | MANUAL | NO-SIGNAL: %s |\n' "$1" "$2" >> "$3"; }
: > "$TM/toy.md"; row TXT-OPEN PASS "$TM/toy.md"; rowm TXT-ROUTE "the pane answered from the toy prompt" "$TM/toy.md"; row TXT0 PASS "$TM/toy.md"
chk "one MANUAL/no-signal row makes the run invalid" 1 "$(tt_invalid "$TM/toy.md")"
: > "$TM/clean.md"; row TXT-OPEN PASS "$TM/clean.md"; row TXT0 PASS "$TM/clean.md"
chk "no such row, nothing to invalidate"         0 "$(tt_invalid "$TM/clean.md")"
: > "$TM/skip.md"; row TXT4 SKIP "$TM/skip.md"
chk "a SKIP row counts too"                      1 "$(tt_invalid "$TM/skip.md")"
: > "$TM/plainmanual.md"; row TXT0 MANUAL "$TM/plainmanual.md"
chk "MANUAL without NO-SIGNAL is not a no-signal" 0 "$(tt_invalid "$TM/plainmanual.md")"
: > "$TM/invalid.md"; printf '| TXT0 | what it proves | INVALID | INVALID: the dump n0 could not be certified - the dump command failed |\n' >> "$TM/invalid.md"
chk "an INVALID row makes the run not-green"      1 "$(tt_invalid "$TM/invalid.md")"
: > "$TM/invcontrol.md"; printf '| TXT0 | what it proves | INVALID | INVALID: the dump n0 could not be certified |\n| TXT-OPEN | what it proves | PASS | open.xml |\n' >> "$TM/invcontrol.md"
chk "a control leg with an INVALID text row is not green" 1 "$(tt_bad "$TM/invcontrol.md" notext)"
rm -rf "$TM"

echo "== the population line counts rows, not lines =="
TW=$(mktemp -d)
{ printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n'
  printf '| TXT-OPEN | what it proves | PASS | open.xml |\n'
  printf '| TXT0 | what it proves | FAIL | n0.xml |\n'
  printf '| TXT1 | what it proves | MANUAL | NO-SIGNAL: nothing on screen |\n'
  printf '\nDeclared rows: 3; written: 3; skipped: 0\n'; } > "$TW/three.md"
chk "three verdict rows are three, not the header and separator" 3 "$(tt_written "$TW/three.md")"
: > "$TW/empty.md"; printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$TW/empty.md"
chk "a header and a separator are no rows"       0 "$(tt_written "$TW/empty.md")"
rm -rf "$TW"

echo "== the control's mutation still says what the control assumes =="
MUT=$HERE/mutations/terminal-text-off.patch
chk "the mutation patch exists"                 1 "$([ -f "$MUT" ] && echo 1 || echo 0)"
chk "it turns the pane's accessibility off"     1 "$(grep -c 'IMPORTANT_FOR_ACCESSIBILITY_NO' "$MUT" 2>/dev/null | grep -q '^[1-9]' && echo 1 || echo 0)"
chk "it drops the node's content description"   1 "$(grep -c 'node is reported with no text' "$MUT" 2>/dev/null | grep -q '^[1-9]' && echo 1 || echo 0)"
chk "it names itself, so a reader can find it"  1 "$(grep -c 'QA mutation terminal-text-off' "$MUT" 2>/dev/null | grep -q '^[1-9]' && echo 1 || echo 0)"

echo
echo "checks $N, failed $BAD"
[ "$BAD" = 0 ] || exit 1
