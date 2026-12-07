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

# fixture 6: a self-test that generates its fixture rows into a heredoc is not counted as population, and it needs
# no list to say so. The generated script is built with printf here, because this file is itself scanned.
d=$OUT/heredoc-gen; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf 'res REALROW "d" 1 "e"\ncat > "$tmp/harness.sh" <<H\nres REALROW "d" 1 "e"\nres FAKE1 "d" 1 "e"\nH\n' > "$d/rows_selftest.sh"
ck "generated rows in a heredoc: both directions clean" 0 "$(run "$d" both)"
ck "generated rows in a heredoc: nothing was skipped by a list" 0 "$(grep -q 'fixtures skipped: 0' "$OUT/last.txt"; echo $?)"
ck "generated rows in a heredoc: the fixture id is not counted" 1 "$(named FAKE1)"

# fixture 7: a # qa-fixtures: list in a self-test is a defect now. The heredoc rule replaced it, and a list is
# correct exactly as long as nobody forgets it - so carrying one is an error, not a no-op.
d=$OUT/list-selftest; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf '# qa-fixtures: FAKE1\ncat > "$tmp/harness.sh" <<H\nres REALROW "d" 1 "e"\nH\n' > "$d/rows_selftest.sh"
ck "a fixture list in a self-test: exit" 1 "$(run "$d" rows)"
ck "a fixture list in a self-test: it is reported as retired" 0 "$(named 'list is retired')"

# fixture 8: the same line in a row script is a defect too, and for the older reason as well - one comment there
# would take real rows out of the population.
d=$OUT/list-prod; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf '# qa-fixtures: FAKE1\nres REALROW "d" 1 "e"\nres FAKE1 "d" 1 "e"\n' > "$d/rows.sh"
ck "a fixture list in a row script: exit" 1 "$(run "$d" rows)"
ck "a fixture list in a row script: it is reported as retired" 0 "$(named 'list is retired')"
ck "a fixture list in a row script: the row stays in the population" 0 "$(named 'named in no doc and no inventory: 1')"

# fixture 9: the heredoc rule is about the heredoc, not about the id. A self-test that also declares the same id in
# its own body declares a real row there, and that one is counted.
d=$OUT/heredoc-and-body; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | REALROW |\n' > "$d/doc.md"
printf 'cat > "$tmp/harness.sh" <<H\nres F01 "d" 1 "e"\nH\nres REALROW "d" 1 "e"\nres F01 "d" 1 "e"\n' > "$d/rows_selftest.sh"
ck "heredoc plus a real declaration of the same id: the body one counts" 1 "$(run "$d" rows)"
ck "heredoc plus a real declaration of the same id: it is the id named" 0 "$(named F01)"

echo
# fixture 10: a '#' inside a single-quoted argument does not comment the row out. This is the shape that hid three
# real rows in run_f01_f22.sh: a grep for an XML entity (&#10;) earlier on the same line. The parser reads quote
# state; a check that guesses from "a '#' appeared" calls this row invisible and every population it counts is short.
d=$OUT/hash-single; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | SQROW |\n' > "$d/doc.md"
printf '%s\n' "U=\$(grep -c 'a&#10;b' f); res SQROW \"d\" 1 \"e\"" > "$d/rows.sh"
ck "'#' inside a single-quoted argument: the row is counted" 0 "$(run "$d" doc)"
ck "'#' inside a single-quoted argument: rows direction is clean" 0 "$(run "$d" rows)"

# fixture 11: a declaration inside a double-quoted string is not a row. Counted, it inflates the population with a
# line of prose - which is how "the selected row AND the unselected rows" once became a row called AND.
d=$OUT/in-double-quotes; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | DQROW |\n' > "$d/doc.md"
printf '%s\n' 'MSG="res DQROW \"d\" 1 \"e\""' 'res OKROW "d" 1 "e"' > "$d/rows.sh"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | DQROW, OKROW |\n' > "$d/doc.md"
ck "declaration inside a double-quoted string: doc naming it fails" 1 "$(run "$d" doc)"
ck "declaration inside a double-quoted string: it is the one named" 0 "$(named DQROW)"

# fixture 12: a real comment still hides a declaration, and a trailing comment after a real one does not.
d=$OUT/hash-comment; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | CMTROW, TRAILROW |\n' > "$d/doc.md"
printf '%s\n' '# res CMTROW "d" 1 "e"' 'res TRAILROW "d" 1 "e"  # a note after the row' > "$d/rows.sh"
ck "a real comment hides its declaration: exit" 1 "$(run "$d" doc)"
ck "a real comment hides its declaration: that is the id named" 0 "$(named CMTROW)"
ck "a trailing comment does not hide the row: rows direction is clean" 0 "$(run "$d" rows)"

# fixture 13: a declaration inside a heredoc body is NOT a declaration of that script, in a production script and
# not only in a self-test. The doc here names OKROW and deliberately does not name HDRROW: if the heredoc body were
# counted, the rows direction would red on a row named in no doc, so exit 0 is the assertion.
d=$OUT/heredoc-body; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | OKROW |\n' > "$d/doc.md"
printf '%s\n' 'cat > harness.sh <<H' 'res HDRROW "d" 1 "e"' 'H' 'res OKROW "d" 1 "e"' > "$d/rows.sh"
ck "a heredoc body is not a declaration in a production script: both directions clean" 0 "$(run "$d" both)"
ck "a heredoc body is not a declaration: HDRROW is not the id named" 1 "$(named HDRROW)"

# fixture 14: the scan owns one table - the one whose header ends in a Checks cell - and ignores any other table in
# the same file. An unrelated table whose last cell looks like an id used to be read as a coverage claim, so the
# document's layout was load-bearing for the check. Nothing in the second table may change the verdict.
d=$OUT/two-tables; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | OWNED1 |\n' > "$d/doc.md"
printf '\n## Generated counts\n\n| Area | Ids | Emissions |\n| --- | --- | --- |\n| something | 3 | NOTAROW |\n' >> "$d/doc.md"
printf 'res OWNED1 "d" 1 "e"\n' > "$d/rows.sh"
ck "a second table naming an undeclared id changes nothing: doc direction" 0 "$(run "$d" doc)"
ck "a second table naming an undeclared id changes nothing: rows direction" 0 "$(run "$d" rows)"
ck "the unrelated table's cell was not read as an id" 1 "$(named NOTAROW)"


# fixtures 15-16: matrix_counts.py, the tool that replaces the hand-kept multipliers. Its whole value is going red
# when the file and the scripts disagree, so both halves are asserted: a correct section passes, one changed digit
# reds and names the row, and a matrix with no section at all reds rather than passing vacuously.
MC="$HERE/matrix_counts.py"; [ "${SABOTAGE:-0}" = 1 ] && MC="$OUT/stub.sh"
mcnamed() { grep -q -- "$1" "$OUT/mc.txt"; echo $?; }   # 0 when the text was named in matrix_counts output
mc() { # dir -> exit code, output left in $OUT/mc.txt
  python3 "$MC" --doc "$1/doc.md" --scripts "$1" --check > "$OUT/mc.txt" 2>&1; echo $?
}
d=$OUT/mc-stale; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | CNT1, CNT2 |\n' > "$d/doc.md"
printf '%s\n' 'res CNT1 "d" 1 "e"' 'res CNT2 "d" 1 "e"' > "$d/rows.sh"
python3 "$MC" --doc "$d/doc.md" --scripts "$d" --emit > /dev/null 2>&1
ck "generated section matches its scripts" 0 "$(mc "$d")"
sed -i 's/- thing: 2 ids, 2 emissions/- thing: 3 ids, 2 emissions/' "$d/doc.md"
ck "one digit changed: exit" 1 "$(mc "$d")"
ck "one digit changed: the row is named" 0 "$(mcnamed 'thing: 3 ids')"

d=$OUT/mc-nosection; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | CNT1 |\n' > "$d/doc.md"
printf 'res CNT1 "d" 1 "e"\n' > "$d/rows.sh"
ck "no generated section: exit" 1 "$(mc "$d")"
ck "no generated section: it says so" 0 "$(mcnamed 'no generated section')"

echo
echo "selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ] || exit 1
