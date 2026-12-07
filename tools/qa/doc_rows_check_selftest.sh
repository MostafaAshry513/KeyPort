#!/usr/bin/env bash
# Self-test for doc_rows_check.py, without the real tree.
# Usage: doc_rows_check_selftest.sh [outdir]
#
# The tool's two directions are the thing that can be wrong, so each is fed a fixture where the answer is
# known: a doc naming a row nobody wrote, a doc missing a row that is written, a row declared mid-line, a row
# that only exists in a comment, and a padded id range. A tool that always answered "clean" would fail four of
# these; SABOTAGE=1 swaps in exactly that tool and the self-test must go red.
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-/tmp/drc-selftest}; rm -rf "$OUT"; mkdir -p "$OUT"
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 ($3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }

if [ "${SABOTAGE:-0}" = 1 ]; then
  printf '#!/bin/sh\nexit 0\n' > "$OUT/stub.sh"; chmod +x "$OUT/stub.sh"; TOOL="$OUT/stub.sh"
  echo "SABOTAGE=1: tool replaced by one that always exits 0"
else
  TOOL="$HERE/doc_rows_check.py"
fi
run() { # dir direction -> exit code, output left in $OUT/last.txt
  python3 "$TOOL" --doc "$1/doc.md" --scripts "$1" --direction "$2" > "$OUT/last.txt" 2>&1; echo $?
}
named() { grep -q -- "$1" "$OUT/last.txt"; echo $?; }   # 0 when the id was named in the output

# fixture 1: the doc and the scripts agree, including a row declared mid-line
d=$OUT/ok; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | MIDROW, AB01-AB02 |\n' > "$d/doc.md"
printf 'A=$(true); res MIDROW "d" 1 "e"\nres AB01 "d" 1 "e"\nres AB02 "d" 1 "e"\n' > "$d/rows.sh"
ck "clean fixture: doc direction" 0 "$(run "$d" doc)"
ck "clean fixture: rows direction" 0 "$(run "$d" rows)"

# fixture 2: the doc names a row nobody wrote (the F19 x2 shape)
d=$OUT/phantom; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | PHANTOM1 |\n' > "$d/doc.md"
printf 'res OTHERROW "d" 1 "e"\n' > "$d/rows.sh"
ck "doc names a row nobody wrote: exit" 1 "$(run "$d" doc)"
ck "doc names a row nobody wrote: it is named" 0 "$(named PHANTOM1)"

# fixture 3: a row that exists and the doc never mentions (the invisible-row shape)
d=$OUT/invisible; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | KNOWN |\n' > "$d/doc.md"
printf 'res KNOWN "d" 1 "e"\nres HIDDEN "d" 1 "e"\n' > "$d/rows.sh"
ck "row missing from the doc: exit" 1 "$(run "$d" rows)"
ck "row missing from the doc: it is named" 0 "$(named HIDDEN)"

# fixture 4: a declaration inside a comment is not a row
d=$OUT/commented; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | GHOST |\n' > "$d/doc.md"
printf '# res GHOST "d" 1 "e"\nres LIVE "d" 1 "e"\n' > "$d/rows.sh"
ck "commented declaration does not satisfy the doc" 1 "$(run "$d" doc)"

# fixture 5: a padded range keeps its padding (EF01-EF03 is not EF1-EF3)
d=$OUT/padded; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | AB01-AB03 |\n' > "$d/doc.md"
printf 'res AB01 "d" 1 "e"\nres AB02 "d" 1 "e"\n' > "$d/rows.sh"
ck "padded range: the missing member fails the doc" 1 "$(run "$d" doc)"
ck "padded range: AB03 is the one named" 0 "$(named AB03)"

# fixture 6: a self-test that GENERATES its fixture rows is not counted as population, and the skip is printed.
# The generated script is built with printf rather than a heredoc here, because this file is itself scanned: a
# literal `# qa-fixtures:` line at column 0 in it would be read as this self-test's own declaration.
d=$OUT/fixtures; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf '# qa-fixtures: FAKE1\ncat > "$tmp/harness.sh" <<H\nres REALROW "d" 1 "e"\nres FAKE1 "d" 1 "e"\nH\n' > "$d/rows_selftest.sh"
ck "generated fixture: rows direction is clean" 0 "$(run "$d" rows)"
ck "generated fixture: the skip is counted and printed" 0 "$(grep -q 'fixtures skipped: 1' "$OUT/last.txt"; echo $?)"
ck "generated fixture: the id is named in the skip line" 0 "$(named FAKE1)"
ck "generated fixture: no defect is reported" 0 "$(grep -q 'defects, not skips' "$OUT/last.txt" && echo 1 || echo 0)"

# fixture 7: the same script with the declaration removed must go red - otherwise the marker is decoration
d=$OUT/nofixtures; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf 'cat > "$tmp/harness.sh" <<H\nres REALROW "d" 1 "e"\nres FAKE1 "d" 1 "e"\nH\n' > "$d/rows_selftest.sh"
ck "undeclared fixture: the row is counted again" 1 "$(run "$d" rows)"
ck "undeclared fixture: it is named as unlisted" 0 "$(named FAKE1)"
ck "undeclared fixture: nothing is reported as skipped" 0 "$(grep -q 'fixtures skipped: 0' "$OUT/last.txt"; echo $?)"

# fixture 8: RULE 1. A row script may not declare fixtures at all - one comment line there would take real rows out
# of the population, which is the hole the declaration was meant to make visible rather than a licence to widen it.
d=$OUT/proddecl; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf '# qa-fixtures: FAKE1\nres REALROW "d" 1 "e"\nres FAKE1 "d" 1 "e"\n' > "$d/rows.sh"
ck "production script with a fixture list: exit" 1 "$(run "$d" rows)"
ck "production script with a fixture list: it is a defect, not a skip" 0 "$(named 'only honoured in a')"
ck "production script with a fixture list: nothing is skipped" 0 "$(grep -q 'fixtures skipped: 0' "$OUT/last.txt"; echo $?)"
ck "production script with a fixture list: the id stays in the population" 0 "$(named 'named in no doc and no inventory: 1')"

# fixture 9: RULE 2. Inside a self-test the list covers only what the self-test generates. An id it also declares in
# its own body is a row of that self-test, so the skip would hide a real row.
d=$OUT/selffordreal; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf '# qa-fixtures: F01\ncat > "$tmp/harness.sh" <<H\nres F01 "d" 1 "e"\nH\nres REALROW "d" 1 "e"\nres F01 "d" 1 "e"\n' > "$d/rows_selftest.sh"
ck "selftest declaring a fixture id for real: exit" 1 "$(run "$d" rows)"
ck "selftest declaring a fixture id for real: it is a defect" 0 "$(named 'declares the id for real')"
ck "selftest declaring a fixture id for real: the generated one is still skipped" 0 "$(grep -q 'fixtures skipped: 1' "$OUT/last.txt"; echo $?)"

echo
echo "selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ] || exit 1
