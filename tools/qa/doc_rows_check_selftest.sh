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

# fixture 0: A WORD BESIDE A SHAPED ID IS PROSE UNLESS A SCRIPT DECLARES IT. "UTF-16LE BOM" put BOM in the doc
# population because a shaped id stood in the same segment, and the check then reported a row no script declares for a
# sentence about an encoding. Both directions are here because a rule that stops BOM must not stop TREE.
d=$OUT/word; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| enc | a | y | - | - | the BOM survives a restore; TREE, AB01 |\n' > "$d/doc.md"
printf 'res TREE "d" 1 "e"\nres AB01 "d" 1 "e"\n' > "$d/rows.sh"
run "$d" doc >/dev/null
ck "a word beside a shaped id that no script declares is not a row" 1 "$(named 'BOM')"
# TREE IS THE OTHER DIRECTION: the same rule must keep a word the scripts do declare, so this fixture is clean only when
# BOM is dropped and TREE is kept - one exit code answers both.
ck "and one the scripts declare is still a row, so the same fixture checks clean" 0 "$(run "$d" doc)"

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


# fixtures 17-20: THE GUARD CELL SAYS WHAT THE ROW ACTUALLY READ, and the case that matters is the one where the
# two disagree. doc_rows_check.py assigns a row the nearest ${NAME:-0} within 25 lines - a fact about the file's
# layout - and labels it (proximity) when the row's own body does not read that name. A label nothing tests is the
# mechanism grading itself, so each answer here is asserted on a fixture whose answer is known.
idx() { # dir -> 0 when an index was written; the cell for an id is printed by cell()
  python3 "$TOOL" --doc "$1/doc.md" --scripts "$1" --emit-index "$OUT/idx.md" > "$OUT/idx.txt" 2>&1; echo $?
}
cell() { # id -> that row's Guard cell from the index just written, empty when the row is not in it
  # BY FIELD, NOT BY EVERYTHING AFTER THE FIFTH BAR. The sed that stood here took the rest of the line after the fifth
  # field, which was the Guard cell until c17e3998 gave every row a Step column - after that it returned "GDR | -" and
  # four fixtures read a cell the helper had glued to its neighbour (host_all's "doc rows check self-test", 38 passed 4
  # failed, red from c17e3998 onward). The helper is named for the Guard cell and keeps that contract: field 7 of
  # | Row | Script | Line | Kind | Mutation | Guard | Step |, with the whitespace trimmed.
  awk -F'|' -v id="$1" '$2 ~ "^ *"id" *$" {gsub(/^[ \t]+|[ \t]+$/, "", $7); print $7; exit}' "$OUT/idx.md" 2>/dev/null
}
d=$OUT/guard-derived; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | GDROW |\n' > "$d/doc.md"
printf '%s\n' 'GDR=${GDR:-0}' 'res GDROW "d" $([ "$GDR" = 1 ] && echo 1 || echo 0) "e"' > "$d/rows.sh"
ck "guard the row reads on its own line: an index is written" 0 "$(idx "$d")"
ck "guard the row reads on its own line: named, and not marked proximity" GDR "$(cell GDROW)"

d=$OUT/guard-disagree; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | GXROW |\n' > "$d/doc.md"
# REAL is what the verdict reads; DECOY is nearer the row, so the 25-line rule picks DECOY and the two disagree.
printf '%s\n' 'REAL=${REAL:-0}' 'DECOY=${DECOY:-0}' 'res GXROW "d" $([ "$REAL" = 1 ] && echo 1 || echo 0) "e"' > "$d/rows.sh"
ck "the two disagree: an index is written" 0 "$(idx "$d")"
ck "the two disagree: the cell names the assigned guard AND the one the row reads" \
   'DECOY (proximity; the row reads REAL)' "$(cell GXROW)"

d=$OUT/guard-none; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | GNROW |\n' > "$d/doc.md"
printf '%s\n' 'GNR=${GNR:-0}' 'OK=1' 'res GNROW "d" $OK "e"' > "$d/rows.sh"
idx "$d" >/dev/null
ck "the row reads no default at all: the bare mark stays" 'GNR (proximity)' "$(cell GNROW)"

d=$OUT/guard-helper; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | GHROW |\n' > "$d/doc.md"
printf '%s\n' 'gh_ok() { [ "${GHG:-0}" = 1 ]; }' 'GHG=${GHG:-0}' 'res GHROW "d" $(gh_ok; echo $?) "e"' > "$d/rows.sh"
idx "$d" >/dev/null
ck "a guard read only through a helper: still counted as read (the derived side keeps the helper half)" \
   GHG "$(cell GHROW)"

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

# A BARE ACRONYM IS NOT A ROW ID, AND A WORD ID STILL IS. The rule is that an id carries a digit, a hyphen, or a name
# in the reader's WORD_IDS list. This fixture is the defect that produced it: a clause in prose says "the launch's own
# document URI", the reader took URI for a row id, and both directions reded on a correct tree. TREE is the control -
# a real row id with no digit and no hyphen - so the fixture fails if the rule is tightened into uselessness.
d=$OUT/acronym; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | the picker opens from the launch'"'"'s own document URI and lists flow.py, ACR-OPEN, ACR-TREE, TREE |\n' > "$d/doc.md"
printf '%s\n' 'res ACR-OPEN "d" 1 "e"' 'res ACR-TREE "d" 1 "e"' 'res TREE "d" 1 "e"' > "$d/rows.sh"
ck "a prose acronym is not a doc id: doc direction" 0 "$(run "$d" doc)"
ck "a prose acronym is not a doc id: rows direction" 0 "$(run "$d" rows)"
ck "the acronym is named as an orphan if it is read as one" 1 "$(named 'URI ')"

# A DOTTED TOKEN IS ID-SHAPED AND REFUSED, AND THE READER SAYS SO. Zero of QA_MATRIX's 778 ids carry a dot (measured
# 2026-12-29), so widening the pattern would buy nothing and would re-open a shape the tree has stopped using - the first
# prose "1.0" after a capitalised word would become a claimed id with no row. The blind spot stays; it just names itself
# now, with the file and line, and points at the declaration that DOES work for a family built at run time.
d=$OUT/dotted; mkdir -p "$d"
printf '| Feature | x | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n| thing | a | y | - | - | the viewer fits at DOT1.0 and DOT1.3, read by viewer_fit.py |\n' > "$d/doc.md"
printf '%s\n' 'res DOT1 "d" 1 "e"' > "$d/rows.sh"
ck "a dotted token is not read as an id" 0 "$(run "$d" doc)"
ck "the blind spot names itself" 0 "$(named 'DOTTED-NOT-ID DOT1.0')"
ck "and says where it looked" 0 "$(named 'doc.md:3')"
ck "and points at the declaration that works" 0 "$(named 'ROW-FAMILY')"

echo
echo "selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ] || exit 1
