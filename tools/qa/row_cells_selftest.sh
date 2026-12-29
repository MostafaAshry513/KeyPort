#!/usr/bin/env bash
# row_cells_selftest.sh - prove a gate member's row writer cannot put a pipe into the ledger's columns.
#
# WHY THIS EXISTS
#   A results.md row is pipe-delimited and both readers that decide anything - the gate's aggregate and gate_entry_check -
#   split it on pipes. A row that interpolates captured device text into a cell can shift its own columns with one pipe
#   from the device: the row does not merely fail to be read, it moves its verdict and its evidence. The mechanism was
#   proved on GAP-FS-REVOKE, where a captured shell error carrying a pipe produced a seven-field line where a well-formed
#   row has six.
#
#   tools/qa/lib/row_cells.inc.sh holds the sanitiser and the two writers ten members carried word for word; the members
#   whose writers carry logic of their own call row_flatten() in place. This test feeds every row writer of every gate
#   member a cell with a pipe and a cell with a newline, and requires six fields and one line. It carries its own control:
#   a writer with the pre-patch body must produce seven fields and an extra line, so the checks are shown to be able to
#   fail rather than assumed to be able to.
#
# USAGE
#   bash tools/qa/row_cells_selftest.sh        run from the repo root
# Exit 0 when every writer holds its line, 1 when one does not, 2 when the sanitiser is missing - reaching nothing is not
# a pass.
set -u

INC=tools/qa/lib/row_cells.inc.sh
MEMBERS="gate_walk.sh gap_rows.sh bracket_rows.sh bar_clipboard_rows.sh pal_rail_rows.sh merged_flip_rows.sh completion_ime_rows.sh pty_rows.sh ime_overlay_rows.sh arabic_ime_rows.sh tablet_rows.sh qa_touch.sh caret_rows.sh"

[ -f "$INC" ] || { echo "row_cells_selftest: $INC is missing; the sanitiser this test exists for is not on the tree"; exit 2; }
INC_ABS=$(cd "$(dirname "$INC")" && pwd)/$(basename "$INC")

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pass=0; fail=0
check() { # name condition
  if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi
}

# The row writers a member defines itself: a function whose body writes a ledger line beginning "| $1 | $2 |". A member
# that shares its writers with the include defines none and comes back empty, which is correct - the include is fed
# directly further down.
extract() { # $1 = member path, $2 = names|src
  # BRACE-MATCHED, NOT LINE-MATCHED. The first version ended a body at the first line that was exactly '}', which is
  # wrong for a writer whose closing brace shares a line with its last statement: the span ran on into the next
  # function, the extracted file defined two writers where the member has one, and one member read as "shares its
  # writers" while another was fed a body it never had. A definition ends where its braces balance.
  python3 - "$1" "$2" <<'PYX'
import re, sys
s = open(sys.argv[1], encoding='utf-8', errors='replace').read()
names, bodies = [], []
for m in re.finditer(r'(?m)^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)', s):
    fn = m.group(1)
    i = s.find('{', m.start())
    if i < 0:
        continue
    depth, j = 0, i
    while j < len(s):
        if s[j] == '{':
            depth += 1
        elif s[j] == '}':
            depth -= 1
            if depth == 0:
                j += 1
                break
        j += 1
    body = s[m.start():j]
    if '>> "$OUT/results.md"' in body and 'echo "| ' in body and ('| $r |' in body or '| $3 |' in body):
        names.append(fn); bodies.append(body)
print('\n'.join(names if sys.argv[2] == 'names' else bodies))
PYX
}

# Everything a writer asks the device for is stubbed; the writer itself, row_flatten and the ledger line are the real
# ones, read out of the member and the include.
cat > "$tmp/stubs.sh" <<'EOS'
alive() { return 0; }
crashed() { return 1; }
app_guard() { return 0; }
win_advance() { :; }
precondition_unmet() { return 1; }
dump_last_ok() { return 0; }
dump_last_name() { echo sFIXTURE; }
dump_last_reason() { echo 'the dump command failed'; }
dump_last_consume() { :; }
EOS

PIPE='captured | pipe'
NL=$(printf 'captured\nnewline')

for m in $MEMBERS; do
  if [ ! -f "tools/qa/$m" ]; then echo "  FAIL $m is not on the tree"; fail=$((fail+1)); continue; fi
  w=$(extract "tools/qa/$m" names)
  if [ -z "$w" ]; then
    check "$m shares its writers with $INC (nothing of its own to feed)" 'true'
    continue
  fi
  extract "tools/qa/$m" src > "$tmp/w_$m.sh"
  d="$tmp/d_$m"; mkdir -p "$d"; : > "$d/results.md"; : > "$d/logcat-full.txt"
  calls=0
  {
    echo 'OUT="$1"'
    echo ". \"$tmp/stubs.sh\""
    echo ". \"$INC_ABS\""
    echo ". \"$tmp/w_$m.sh\""
    for fn in $w; do
      echo "$fn T1 'a feature' 1 \"\$PIPE\" \"\$PIPE\""
      echo "$fn T2 'a feature' 1 \"\$NL\" \"\$NL\""
      calls=$((calls+2))
    done
  } > "$d/run.sh"
  ( cd "$d" && PIPE="$PIPE" NL="$NL" bash run.sh "$d" >/dev/null 2>&1 )
  bad=$(awk -F'|' '/^\| T1 /{ if (NF != 6) print NR": "NF }' "$d/results.md" | tr '\n' ' ')
  # ROWS, NOT LINES: the ledger may also carry a comment line (the device-lost statement is one), and this case is about a
  # newline inside a cell adding a ROW. Counting every line would make it fail on a comment that no reader counts.
  # THE READ DOES NOT TOLERATE FAILING. It used to be `grep -c ... 2>/dev/null || true`, which turned a ledger this fixture
  # never wrote into a count of 0 and a passing case about the writer. Without the tolerance a missing file leaves the
  # count empty and the case below fails, which is the truth about this fixture.
  lines=$(grep -c '^| ' "$d/results.md")
  check "$m: $(echo $w | wc -w) writer(s) keep a piped cell at six fields" '[ -z "$bad" ]'
  [ -z "$bad" ] || echo "     split rows (line: fields): $bad"
  check "$m: a newline in a cell adds no line ($lines line(s) for $calls call(s))" '[ -s "$d/results.md" ] && [ "${lines:-0}" = "$calls" ]'
done

# THE SHARED WRITERS, FED DIRECTLY. Ten members define none of their own, so the include has to be fed itself or a broken
# include would read as ten passes and one untested file.
d="$tmp/d_shared"; mkdir -p "$d"; : > "$d/results.md"
{
  echo 'OUT="$1"'
  echo ". \"$tmp/stubs.sh\""
  echo ". \"$INC_ABS\""
  echo 'res T1 "a feature" 1 "$PIPE"'
  echo 'resm T2 "a feature" 1 "$PIPE"'
  echo 'res T3 "a feature" 1 "$NL"'
} > "$d/run.sh"
( cd "$d" && PIPE="$PIPE" NL="$NL" bash run.sh "$d" >/dev/null 2>&1 )
shared_bad=$(awk -F'|' '/^\| T[12] /{ if (NF != 6) print NR": "NF }' "$d/results.md" | tr '\n' ' ')
shared_lines=$(grep -c '^| ' "$d/results.md")
# SABOTAGE=1 makes this case's condition false, so mutation_harness.py can prove the file is able to fail.
SAB=0; if [ "${SABOTAGE:-0}" = 1 ]; then SAB=1; fi
check "the shared writers keep a piped cell at six fields" '[ "$SAB" = 0 ] && [ -z "$shared_bad" ]'
check "and a newline in a cell adds no line (3 calls wrote ${shared_lines:-0} line(s))" '[ -s "$d/results.md" ] && [ "${shared_lines:-0}" = 3 ]'

# THE CONTROL. The pre-patch writer, word for word: the same pipe must add a field and the same newline a line.
d="$tmp/d_control"; mkdir -p "$d"; : > "$d/results.md"
{
  echo 'OUT="$1"'
  echo ". \"$tmp/stubs.sh\""
  echo 'res() { local r=PASS; [ "$3" = 1 ] || r=FAIL'
  echo '  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }'
  echo '  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }'
  echo '  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }'
  echo 'res T1 "a feature" 1 "$PIPE"'
  echo 'res T2 "a feature" 1 "$NL"'
} > "$d/run.sh"
( cd "$d" && PIPE="$PIPE" NL="$NL" bash run.sh "$d" >/dev/null 2>&1 )
ctl_nf=$(awk -F'|' '/^\| T1 /{print NF}' "$d/results.md" | head -1)
ctl_lines=$(grep -c '' "$d/results.md" 2>/dev/null || true)
check "CONTROL: the pre-patch writer splits a piped cell into seven fields (it is ${ctl_nf:-0})" '[ "${ctl_nf:-0}" = 7 ]'
check "CONTROL: and a newline becomes a second ledger line (two calls wrote ${ctl_lines:-0} line(s), expect 3)" '[ "${ctl_lines:-0}" = 3 ]'

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, proved on the real emitter in both directions. This is the guard resm
# was missing: with adb unreachable the row keeps MANUAL and its NO-SIGNAL evidence, and with adb reachable but the app dead
# it is still a FAIL, because that is a measurement. resn's guard was proved by hand when it landed (1352b236) and left no
# case; this one leaves the case.
lostdir="$tmp/lost"; mkdir -p "$lostdir"; : > "$lostdir/results.md"; : > "$lostdir/logcat-full.txt"
cat > "$lostdir/run.sh" <<'EOS'
set -u
OUT="$1"
. "tools/qa/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/dump.inc.sh"   # DUMP_REASON: row_cells.inc.sh reads the reason dump() left behind, so the lib that assigns it is sourced here too
alive() { return 1; }
crashed() { return 1; }
adb() { return 1; }        # no device
resm LOST "a feature" 1 "the dump failed"
# AND THE ASSERTING WRITER, WHICH IS WHERE THE FAIL CAME FROM: accept_rows wrote five FAILs while its emulator was gone,
# with an empty status line, and the row's own conclusion travelled into the status column. Here the row says FAIL and the
# device is unreachable, so the verdict must be NO-SIGNAL naming it.
res GONE "a feature" 0 "status '' and the app never appeared"
adb() { return 0; }        # a device adb can see
resm REACH "a feature" 1 "the dump failed"
EOS
( cd "$(pwd)" && bash "$lostdir/run.sh" "$lostdir" >/dev/null 2>&1 )
lost_row=$(grep '^| LOST ' "$lostdir/results.md" 2>/dev/null | head -1)
reach_row=$(grep '^| REACH ' "$lostdir/results.md" 2>/dev/null | head -1)
check "resm with NO device keeps MANUAL, not FAIL (row: ${lost_row:-missing})" 'printf "%s" "$lost_row" | grep -q "| MANUAL |"'
gone_row=$(grep '^| GONE ' "$lostdir/results.md" 2>/dev/null | head -1)
check "res with NO device is NO-SIGNAL, not the FAIL the row concluded (row: ${gone_row:-missing})" 'printf "%s" "$gone_row" | grep -q "| NO-SIGNAL |" && printf "%s" "$gone_row" | grep -q "adb get-state failed"'
check "and the row's own conclusion is kept in the cell, not in the status column" 'printf "%s" "$gone_row" | grep -q "the row.s own conclusion was FAIL"'
check "the run marks that it lost the device, once, for the summary to read" 'grep -q "row=GONE" "$lostdir/device-lost.txt"'
check "CONTROL: with a device adb can see the same row is not marked NO-SIGNAL by this guard" '! grep -q "^| REACH | a feature | NO-SIGNAL | NO-SIGNAL: the device was not reachable" "$lostdir/results.md"'
check "resm with a device and a dead app is still FAIL (row: ${reach_row:-missing})" 'printf "%s" "$reach_row" | grep -q "| FAIL |"'

# THE SAME PIPED-CELL CASE, THROUGH resn. rows.inc.sh's NO-SIGNAL emitter wrote its four cells raw, so a '|' or a newline
# in a feature or evidence string split the row - and 25 of the emitter copies it replaces flatten. The sanitiser now lives
# in lib/row_cell_text.inc.sh, which both writer libraries source, and this case is the proof for the second of them.
ndir="$tmp/resn"; mkdir -p "$ndir"; : > "$ndir/results.md"; : > "$ndir/logcat-full.txt"
cat > "$ndir/run.sh" <<'EOS'
set -u
OUT="$1"
. "tools/qa/lib/rows.inc.sh"
adb() { return 0; }
alive() { return 0; }
crashed() { return 1; }
resn N1 "a feature" 0 "captured | pipe"
resn N2 "a feature" 0 "$(printf 'captured\nnewline')"
EOS
( cd "$(pwd)" && bash "$ndir/run.sh" "$ndir" >/dev/null 2>&1 )
n_nf=$(awk -F'|' '/^\| N1 /{print NF}' "$ndir/results.md" | head -1)
n_lines=$(grep -c '' "$ndir/results.md" 2>/dev/null || true)
check "resn flattens a piped cell (N1 has ${n_nf:-0} fields, expect 6)" '[ "${n_nf:-0}" = 6 ]'
check "resn flattens a newline (two calls wrote ${n_lines:-0} line(s), expect 2)" '[ "${n_lines:-0}" = 2 ]'

# THE 3-ARGUMENT FORM AND mark_written, which the deletion batch needs before 35 plain resn copies can go. A copy called as
# `resn ID FEATURE REASON` must not land its reason in the ignored OK slot and write a NO-SIGNAL row with no reason.
adir="$tmp/arity"; mkdir -p "$adir"; : > "$adir/results.md"; : > "$adir/logcat-full.txt"
cat > "$adir/run.sh" <<'EOS'
set -u
OUT="$1"
. "tools/qa/lib/rows.inc.sh"
adb() { return 0; }
alive() { return 0; }
crashed() { return 1; }
WROTE=""
mark_written() { WROTE="$WROTE$1 "; }
resn A1 "a feature" "the picker did not open"
resn A2 "a feature" 0 "the dump failed"
resn A3 "a feature" 0 ""
printf '%s' "$WROTE" > "$OUT/wrote.txt"
EOS
( cd "$(pwd)" && bash "$adir/run.sh" "$adir" > "$adir/stdout.txt" 2>&1 )
a1=$(grep '^| A1 ' "$adir/results.md" 2>/dev/null | head -1)
a2=$(grep '^| A2 ' "$adir/results.md" 2>/dev/null | head -1)
check "resn in its 3-argument form puts the reason in the evidence cell (row: ${a1:-missing})" \
  '[ "$a1" = "| A1 | a feature | NO-SIGNAL | NO-SIGNAL: the picker did not open (app alive at row end: yes) |" ]'
check "and the 4-argument form still reads its evidence from the fourth (row: ${a2:-missing})" \
  '[ "$a2" = "| A2 | a feature | NO-SIGNAL | NO-SIGNAL: the dump failed (app alive at row end: yes) |" ]'
check "resn reaches the script's own mark_written (wrote: $(cat "$adir/wrote.txt" 2>/dev/null))" \
  '[ "$(cat "$adir/wrote.txt" 2>/dev/null)" = "A1 A2 A3 " ]'
# THE OVERLOAD MUST NOT SWALLOW AN EMPTY CELL. A 4-argument call whose evidence is empty is a 4-argument call: $# decides the
# form, never the content of a cell. If this fell into the 3-argument branch the row would read "NO-SIGNAL: 0" - the reason
# slot filled with the ignored OK value - which is the "NO-SIGNAL with no reason" failure arriving through an overload.
a3=$(grep '^| A3 ' "$adir/results.md" 2>/dev/null | head -1)
check "a 4-argument call with an EMPTY evidence cell does not fall into the 3-argument branch (row: ${a3:-missing})" \
  '[ "$a3" = "| A3 | a feature | NO-SIGNAL | NO-SIGNAL:  (app alive at row end: yes) |" ]'
a1_out=$(grep -c "^A1 NO-SIGNAL$" "$adir/stdout.txt" 2>/dev/null || true)
check "and its stdout line names the verdict once (A1 NO-SIGNAL: ${a1_out:-0} match(es))" '[ "${a1_out:-0}" = 1 ]'
a4=$(grep '^| A4 ' "$adir/results.md" 2>/dev/null | head -1)
a5=$(grep '^| A5 ' "$adir/results.md" 2>/dev/null | head -1)

# THE TWO HOOKS, both directions: the default reproduces what the writers did before them, and a caller's hook runs instead.
hdir="$tmp/hooks"; mkdir -p "$hdir"; : > "$hdir/results.md"; printf 'a\nb\nc\n' > "$hdir/logcat-full.txt"
cat > "$hdir/run.sh" <<'EOS'
set -u
OUT="$1"
. "tools/qa/lib/row_cells.inc.sh"
adb() { return 0; }
crashed() { return 1; }
alive() { return 1; }              # the app is not running: the default guard has something to say
res D1 "a feature" 1 "no evidence file named"
printf 'default_close=%s\n' "${ROWLOG:-unset}" >> "$OUT/seen.txt"
row_guard_fail() { ROW_GUARD_WHY="the app was launched in this row's window and is not running at its verdict"; return 0; }
res D2 "a feature" 1 "no evidence file named"
row_post_write() { echo "own" >> "$OUT/post.txt"; }
res D3 "a feature" 1 "no evidence file named"
printf 'after_own=%s\n' "${ROWLOG:-unset}" >> "$OUT/seen.txt"
EOS
( cd "$(pwd)" && bash "$hdir/run.sh" "$hdir" > "$hdir/stdout.txt" 2>&1 )
d1=$(grep '^| D1 ' "$hdir/results.md" 2>/dev/null | head -1)
d2=$(grep '^| D2 ' "$hdir/results.md" 2>/dev/null | head -1)
check "the default guard writes today's sentence (row: ${d1:-missing})" \
  'printf "%s" "$d1" | grep -q "| FAIL | app not running; no evidence file named |"'
check "a caller's row_guard_fail writes its own sentence (row: ${d2:-missing})" \
  'printf "%s" "$d2" | grep -q "| FAIL | the app was launched in this row.s window and is not running at its verdict; no evidence file named |"'
# THE CRASH CHECK HAD NO 127 PROTOCOL AND THE GUARD ABOVE IT DID. A driver that never supplied crashed() got "command not
# found", the `if` took the false branch, and the row wrote its verdict as though no crash had been looked for. Same fixture
# as above with crashed() removed: the row must be NO-SIGNAL and must say which helper the driver owes.
ndir="$tmp/nocrash"; mkdir -p "$ndir"; : > "$ndir/results.md"; printf 'a\nb\n' > "$ndir/logcat-full.txt"
cat > "$ndir/run.sh" <<'EOS'
set -u
OUT="$1"
. "tools/qa/lib/row_cells.inc.sh"
adb() { return 0; }
alive() { return 1; }
res N1 "a feature" 1 "no evidence file named"
EOS
( cd "$(pwd)" && bash "$ndir/run.sh" "$ndir" > "$ndir/stdout.txt" 2>&1 )
n1=$(grep '^| N1 ' "$ndir/results.md" 2>/dev/null | head -1)
check "a driver with no crashed() writes NO-SIGNAL naming the helper (row: ${n1:-missing})" \
  'printf "%s" "$n1" | grep -q "| NO-SIGNAL | NO-SIGNAL: harness: .*does not define crashed()"'

check "the default post-write closes the window (seen: $(tr '\n' ' ' < "$hdir/seen.txt" 2>/dev/null))" \
  'grep -q "default_close=3" "$hdir/seen.txt"'
check "a caller's row_post_write runs instead, and the window is left where it was (own ran: $(wc -l < "$hdir/post.txt" 2>/dev/null | tr -d " "))" \
  '[ "$(wc -l < "$hdir/post.txt" 2>/dev/null | tr -d " ")" = 1 ] && grep -q "after_own=3" "$hdir/seen.txt"'

# CAPTURE, NEVER JUDGE: the four paths, each row shown rather than asserted. A comparison on the alive path alone is a check
# satisfiable by the thing it exists to rule out - it is exactly how paste_rows' deletion was reported IDENTICAL on
# 2026-12-14 while three paths differed.
pdir="$tmp/paths"; mkdir -p "$pdir"
path_row() { # tag, alive_rc, adb_rc, crash_rc, kind
  local tag=$1 arc=$2 dbrc=$3 crc=$4 kind=${5:-}; local d="$pdir/$tag"; mkdir -p "$d"; : > "$d/results.md"; : > "$d/logcat-full.txt"
  cat > "$d/run.sh" <<EOS
set -u
OUT="$d"
. tools/qa/lib/rows.inc.sh
adb() { return $dbrc; }
alive() { return $arc; }
crashed() { return $crc; }
CRASH_KIND="$kind"; CRASH_WHY="the reader was given no window"
resn V1 "a feature" "the picker did not open"
EOS
  bash "$d/run.sh" >/dev/null 2>&1; grep '^| V1 ' "$d/results.md" | head -1; }
p_alive=$(path_row alive 0 0 1); p_dead=$(path_row dead 1 0 1); p_gone=$(path_row gone 0 1 1); p_crash=$(path_row crash 0 0 0); p_nowin=$(path_row nowin 0 0 1 nowindow)
check "alive: NO-SIGNAL, state in the evidence (row: ${p_alive:-missing})" \
  '[ "$p_alive" = "| V1 | a feature | NO-SIGNAL | NO-SIGNAL: the picker did not open (app alive at row end: yes) |" ]'
check "app dead on a visible device: still NO-SIGNAL, and the death is in the evidence (row: ${p_dead:-missing})" \
  '[ "$p_dead" = "| V1 | a feature | NO-SIGNAL | NO-SIGNAL: the picker did not open (app alive at row end: no) |" ]'
check "device gone: NO-SIGNAL and the row says the device was gone (row: ${p_gone:-missing})" \
  '[ "$p_gone" = "| V1 | a feature | NO-SIGNAL | NO-SIGNAL: the picker did not open (app alive at row end: unknown (the device was gone when this row ended)) |" ]'
check "a crash in the row's window: NO-SIGNAL, and the crash is in the evidence (row: ${p_crash:-missing})" \
  '[ "$p_crash" = "| V1 | a feature | NO-SIGNAL | NO-SIGNAL: the picker did not open (app alive at row end: yes); a crash was in this row'"'"'s window |" ]'
check "a crash check with no window: MANUAL and the row says so (row: ${p_nowin:-missing})" \
  'printf "%s" "$p_nowin" | grep -q "the crash check had no log window (the reader was given no window)"'
# NO alive READER IS NOT A DEATH. `! alive` on a script that never defined it is a command-not-found that returns true, so an
# unguarded call writes a false death certificate into the cell.
nd="$pdir/noalive"; mkdir -p "$nd"; : > "$nd/results.md"; : > "$nd/logcat-full.txt"
cat > "$nd/run.sh" <<EOS
set -u
OUT="$nd"
. tools/qa/lib/rows.inc.sh
adb() { return 0; }
crashed() { return 1; }
resn V2 "a feature" "the picker did not open"
EOS
bash "$nd/run.sh" >/dev/null 2>&1
p_noalive=$(grep '^| V2 ' "$nd/results.md" 2>/dev/null | head -1)
check "a script with no alive reader gets the third state, not a death (row: ${p_noalive:-missing})" \
  '[ "$p_noalive" = "| V2 | a feature | NO-SIGNAL | NO-SIGNAL: the picker did not open (app alive at row end: unknown (no alive reader in this script)) |" ]'

# A GLOB IS NOT A CITATION. This gate used to skip any token containing '*', so a cell naming picker-folder*.xml passed
# whether or not a byte was written, and a cell made only of globs passed against an empty output directory - the gate
# that exists to catch an unbacked evidence cell was itself satisfiable by saying less. Three cases, and the middle one is
# the control that matters: a glob that DOES match a real file is still refused, because the rule is "name the file",
# not "expand the glob".
gd=$(mktemp -d)
# PAYLOAD kind=synthetic assumption="a dump the app finished writing is one well-formed hierarchy element with at least one node, which is what the parse check is allowed to require"
printf '<hierarchy rotation="0"><node text="x" bounds="[0,0][1,1]"/></hierarchy>\n' > "$gd/real.xml"
check "an evidence cell naming a file the run wrote passes" \
  'OUT="$gd"; . "$INC_ABS"; row_evidence_missing "real.xml"'
# PAYLOAD kind=synthetic assumption="a dump killed mid-write stops inside the root element and carries no closing tag, so it is the parse failure this case needs and not a missing file"
printf "<hierarchy rotation=\"0\"><node text=\"x\"" > "$gd/trunc.xml"
check "an evidence cell naming an xml dump that was cut off mid-write fails, and says so" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "trunc.xml" && case "$ROW_EVIDENCE_MISSING" in *"does not parse as XML"*) true;; *) false;; esac'
check "a cell naming a device path is not a host citation - it is recorded, not looked for under OUT" \
  'OUT="$gd"; . "$INC_ABS"; row_evidence_missing "good read: /sdcard/u.xml" && case "$ROW_EVIDENCE_DEVICE" in */sdcard/u.xml*) true;; *) false;; esac'
check "the control for the same cell: the identical name without its leading slash IS a host citation and reds" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "good read: sdcard/u.xml"'
# PAYLOAD kind=synthetic assumption="a dump written to a subdirectory of OUT is the same bytes as one at its top level, so the relative-path rule is about the path and not about the content"
mkdir -p "$gd/sub" && printf "<hierarchy/>\n" > "$gd/sub/n.xml"
check "a relative path under OUT is checked like any other citation, not skipped for having a slash" \
  'OUT="$gd"; . "$INC_ABS"; row_evidence_missing "sub/n.xml"'
check "and the same relative path when the run did not write it reds" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "sub/absent.xml"'
check "a host output cited with its \$OUT prefix is checked like a bare name - and passes when it exists" \
  'printf "x\\n" > "$gd/prefixed.txt"; OUT="$gd"; . "$INC_ABS"; row_evidence_missing "the window is in $OUT/prefixed.txt"'
check "the control: the same prefixed name when the run did not write it reds" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "the window is in $OUT/absent-window.txt"'
check "a name the row declares a device path is recorded and not looked for under OUT" \
  'OUT="$gd"; . "$INC_ABS"; ROW_DEVICE_FILES="files/settings.json"; row_evidence_missing "the pref read with run-as: files/settings.json" && case "$ROW_EVIDENCE_DEVICE" in *"files/settings.json (declared"*) true;; *) false;; esac'
check "the control: the same name with no declaration is a host citation and reds" \
  'OUT="$gd"; . "$INC_ABS"; unset ROW_DEVICE_FILES; ! row_evidence_missing "the pref read with run-as: files/settings.json"'
check "a declaration for one name does not wave a second undeclared name through" \
  'OUT="$gd"; . "$INC_ABS"; ROW_DEVICE_FILES="files/settings.json"; ! row_evidence_missing "files/settings.json and gap/results.md"; unset ROW_DEVICE_FILES'
check "an evidence cell whose only token is a glob matching NOTHING fails, and says why" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "nothing*.xml" && case "$ROW_EVIDENCE_MISSING" in *"a glob is not a citation"*) true;; *) false;; esac'
check "a glob that matches a real file is still refused - the rule is name the file, not expand the glob" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "real*.xml"'
check "a '*' inside prose is not a filename glob and does not red the row" \
  'OUT="$gd"; . "$INC_ABS"; ATT=3; row_evidence_missing "the panel opened and still held 0 problem rows after $ATT attempt(s), ~$((ATT*6))s of waiting"'
check "an evidence cell naming a file the run did not write still fails" \
  'OUT="$gd"; . "$INC_ABS"; ! row_evidence_missing "absent.xml"'
rm -rf "$gd"

# A SERVER ROW IS NOT GATED ON THE APP, AND ITS CELL STILL HAS TO NAME BYTES THE RUN WROTE. res_srv exists for the rows
# whose subject is the runner's own git repo - gitcmd's fixture row and the two r11a fixture rows, which run before the
# app is installed. On run 50735754406 the r11a fixture rows read FAIL "app not running" for a condition that had passed,
# and their cells named a file inside the server repo, which the writer refuses as evidence. The four cases pin both
# halves and carry their own control: the same state and the same cell written by res() must still produce that FAIL,
# so the pair is shown to differ by the writer rather than by the fixture.
sd=$(mktemp -d); printf 'readings\n' > "$sd/fixture.txt"; : > "$sd/results.md"
OUT="$sd"; . "$INC_ABS"
# THE STUBS ARE THE HOST those rows ran on: a device adb can see, an app pidof cannot find, no crash in the window.
# row_guard_fail is the LIBRARY's, not a stub: the control has to go through the same app-liveness check every row goes
# through, or it would be measuring a stub. alive() is what that check calls, and returning 1 is pidof not finding the app.
adb() { return 0; }; alive() { return 1; }; crashed() { return 1; }
mark_written() { :; }; row_post_write() { :; }
# THE ID IS BORROWED FROM THE ROW THIS WRITER SERVES, not invented: a new id in a script is a row the matrix does not
# name, and doc_rows_check reds a script row named in no doc. GITCMD-FIXTURE is the server-side fixture row, so the four
# fixtures below write under it and are told apart by their feature cell.
res_srv GITCMD-FIXTURE "srv-a" 1 "repo /home/qa/x: tracked -> 1 (fixture.txt)" >/dev/null
res_srv GITCMD-FIXTURE "srv-b" 0 "clean.txt tracked x1, paths in the index: 0" >/dev/null
res GITCMD-FIXTURE "srv-c" 1 "repo /home/qa/x: tracked -> 1 (fixture.txt)" >/dev/null
res_srv GITCMD-FIXTURE "srv-d" 1 "repo /home/qa/x: tracked -> 1 (fixture.txt)" >/dev/null
check "res_srv writes PASS for a server row whose cell names a file the run wrote" \
  'grep -q "| GITCMD-FIXTURE | srv-a | PASS |" "$sd/results.md"'
check "res_srv turns a cell naming a file the run never wrote into NO-SIGNAL, not a FAIL" \
  'grep -q "| GITCMD-FIXTURE | srv-b | NO-SIGNAL |" "$sd/results.md"'
check "the control: the same cell through res() is the FAIL app-not-running that this writer exists to stop" \
  'grep -q "| GITCMD-FIXTURE | srv-c | FAIL | app not running" "$sd/results.md"'
check "the fix: the same dead-app state through res_srv() still writes PASS, because the app is not its subject" \
  'grep -q "| GITCMD-FIXTURE | srv-d | PASS |" "$sd/results.md"'
rm -rf "$sd"

# A NAME INSIDE QUOTES IS SOMETHING THE ROW READ, NOT A FILE IT STANDS ON. Run 50792902840 rewrote four measured
# verdicts because a cell quoting `git status` output - "git status reads 'MM notes.txt'" - was tokenised, notes.txt was
# looked for in $OUT, and the row was turned into NO-SIGNAL over a line of porcelain. Both directions are asserted here,
# because a rule that stops reading quoted names must still refuse an unquoted one.
# PAYLOAD kind=synthetic assumption="the only property this fixture needs is a dump that exists and is not empty: the code under test is row_evidence_missing, which asks whether a cited file is present and non-empty and never parses its contents, so a one-line hierarchy is a sufficient stand-in for a uiautomator dump here"
sd=$(mktemp -d); echo "<hierarchy/>" > "$sd/pane1.xml"
OUT=$sd
row_evidence_missing "the pane opened (pane1.xml); git status reads 'MM notes.txt'" && q=0 || q=1
check "a filename inside quotes is a reading, not a citation, so it does not make a row NO-SIGNAL" '[ "$q" = 0 ]'
row_evidence_missing "the row stands on notes.txt" && q2=0 || q2=1
check "an unquoted filename the run never wrote is still a citation, so the check still bites" '[ "$q2" = 1 ]'
row_evidence_missing 'the pane said "unstage a hunk" and it cited notes.txt' && q3=0 || q3=1
check "a double-quoted name is treated the same as a single-quoted one" '[ "$q3" = 1 ]'
rm -rf "$sd"

# logcap_why: a capture that never wrote a line is the instrument not running, and a row that passes on a zero count
# must carry that sentence instead of a verdict. The middle case is the one that keeps it from firing on a live run.
ld="$tmp/logcap"; mkdir -p "$ld"; : > "$ld/logcat-full.txt"
w_empty=$(OUT="$ld" logcap_why); q_empty=$?
printf 'a line\n' > "$ld/logcat-full.txt"
w_live=$(OUT="$ld" logcap_why); q_live=$?
rm -f "$ld/logcat-full.txt"
w_gone=$(OUT="$ld" logcap_why); q_gone=$?
check "an empty capture yields the sentence, so a zero count cannot be reported as a quiet app" '[ -n "$w_empty" ] && [ "$q_empty" = 0 ]'
check "a capture with lines yields nothing, so a live run is untouched" '[ -z "$w_live" ] && [ "$q_live" = 0 ]'
check "a missing capture yields the sentence too, which is the shape every || true read leaves behind" '[ -n "$w_gone" ]'
rm -rf "$ld"

# logcount: the read and the count separated. A count of zero from a file that was read is a real zero; a file that
# cannot be read is not a zero at all, and a caller that treats them the same grades a row on a number it never took.
# The three cases below are the three answers, and the second is the one every `|| true` read in this suite collapses.
lc="$tmp/logcount"; mkdir -p "$lc"
printf 'nothing here\n' > "$lc/plain.txt"
printf 'hit one\nhit two\n' > "$lc/two.txt"
v_zero=$(logcount hit "$lc/plain.txt"); q_zero=$?
v_two=$(logcount hit "$lc/two.txt"); q_two=$?
v_gone=$(logcount hit "$lc/absent.txt"); q_gone=$?
check "a readable file with no match answers 0 and says so with status 0" '[ "$v_zero" = 0 ] && [ "$q_zero" = 0 ]'
check "a readable file with two matches answers 2" '[ "$v_two" = 2 ] && [ "$q_two" = 0 ]'
check "a file that cannot be read answers status 2 and no count, which is not a zero" '[ -z "$v_gone" ] && [ "$q_gone" = 2 ]'
# THE PICKER ROWS' SHAPE, SIDE BY SIDE. starts() and applines() in picker_guard_rows.sh answer a count or nothing, and the
# rows test the empty case first. These two cases are what makes that safe: grep -c always prints a number, including 0,
# so an empty answer can only be the read failing - and here is the same helper answering 0 for a readable capture and
# nothing at all for one that cannot be read.
v_e0=$(logcount 'nomatch' "$lc/plain.txt" -E); q_e0=$?
v_eg=$(logcount 'nomatch' "$lc/absent.txt" -E); q_eg=$?
check "an ERE count on a readable capture with no match answers 0 and status 0" '[ "$v_e0" = 0 ] && [ "$q_e0" = 0 ]'
check "the same ERE count on an unreadable capture answers nothing and status 2" '[ -z "$v_eg" ] && [ "$q_eg" = 2 ]'
rm -rf "$lc"

echo "row_cells_selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
exit 0
