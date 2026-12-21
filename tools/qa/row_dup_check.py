#!/usr/bin/env python3
"""One row per id: a ledger that carries two DIFFERENT verdicts for one id hides one of them.

WHY THIS EXISTS
  Every reader in this tree keys a row by its first cell and takes the first or the last match: gate_entry_check's
  parse_results, row_population_check's LEDGER_ROW, the aggregate's nested population, and the row gate's own
  `grep '| FAIL |'`. So when one id carries two different verdicts in one ledger, one of them is invisible to every
  reader there is - and whichever one a reader happens to take, the other is a false statement about the same row.

  IT IS NOT HYPOTHETICAL. persist-results-a1a73765.md, a single script's ledger already in this tree's history, carries
  PERSIST-KILL-KIND twice: once FAIL and once MANUAL. A reader that took the MANUAL would have called a row that measured
  a failure "a verdict a human owes", and a reader that took the FAIL would have hidden that the same run also abstained.

  A REPEATED ID WITH THE SAME VERDICT IS NOT THIS DEFECT. r12-rows-results-48363730508-65df48f4.md carries
  RFILE-FOCUS-KpR12Main.kt three times and R12-KT-PRE, R12-KT-DEF and R12-KT-DIAG three times each, all agreeing inside
  each group, because the block walked the same files three times into one ledger. Nothing is hidden by that, and
  reddening it would be noise on a row nobody can act on - so it is printed as a note and the exit stays 0.

  THE INPUT IS ONE SCRIPT'S LEDGER. An aggregate that concatenates several scripts' ledgers repeats each script's own
  environment rows by design: multi-results-f8813642.md carries ENV-KVM, ENV-ADB and MULTI twice each, once per script,
  and that is the aggregate doing its job. Point this at a single script's results.md - which is what the row job's
  step does - and the question it asks is the right one.

WHAT IT CHECKS
  Row lines are '| id | feature | verdict | evidence |'. The header row ('Step'/'ID' with a Status/Result cell), the
  separator, and any line with fewer than four cells are not rows. For every id the row lines are collected; an id with
  more than one row line and more than one distinct verdict is a conflict, and both its verdicts and both its evidence
  cells are printed, so a reader sees which one they were missing. An id with more than one row line and one verdict is
  printed as a note.

  The counts are printed with their population - rows, distinct ids, conflicts, repeats - so a check that read an empty
  file cannot look like a check that read a clean one.

USAGE
  python3 tools/qa/row_dup_check.py --results split-out/results.md
  python3 tools/qa/row_dup_check.py --self-test     prove it can go red
"""
import sys


def rows(text):
    """[(id, verdict, evidence)] for every row line, in ledger order."""
    out = []
    for line in (text or "").splitlines():
        s = line.strip()
        if not s.startswith("|"):
            continue
        cells = [c.strip() for c in s.strip("|").split("|")]
        if len(cells) < 4:
            continue
        rid = cells[0]
        if not rid or rid.lower() in ("id", "step") or set(rid) <= set("-: "):
            continue
        out.append((rid, cells[2], cells[3]))
    return out


def classify(text):
    """(conflicts, repeats): ids whose rows disagree, and ids whose rows all agree, each with every cell."""
    seen, order = {}, []
    for rid, verdict, evidence in rows(text):
        if rid not in seen:
            seen[rid] = []
            order.append(rid)
        seen[rid].append((verdict, evidence))
    conflicts, repeats = [], []
    for rid in order:
        cells = seen[rid]
        if len(cells) < 2:
            continue
        if len({v for v, _ in cells}) > 1:
            conflicts.append((rid, cells))
        else:
            repeats.append((rid, cells))
    return conflicts, repeats


def classify_file(path):
    """(conflicts, repeats) for one script's ledger, read from a path.

    THE ONE RULE, IN ONE PLACE, WITH TWO CALLERS. row_population_check asks this question too - a run that writes a row
    twice has two answers and no reader should pick between them - and it used to ask it with its own copy of the rule,
    which is how a tree ends up with two answers for one question. Different verdicts conflict and red; agreeing repeats
    are a note and do not, because r12-rows-results-48363730508 carries RFILE-FOCUS three times all agreeing (one block
    walked the same files three times) and reddening a real ledger for that is noise nobody can act on.
    """
    with open(path, encoding='utf-8', errors='replace') as f:
        return classify(f.read())


def self_test():
    head = "| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n"
    clean = head + "| A1 | one | PASS | a1.xml |\n| A2 | two | PASS | a2.xml |\n"
    hidden = head + "| A1 | one | FAIL | a1.xml |\n| A1 | one | MANUAL | a1b.xml |\n"
    agree = head + "| A1 | one | PASS | a1.xml |\n| A1 | one | PASS | a1b.xml |\n"
    header_only = head
    cases = [
        ("a ledger with one row per id is clean", clean, [], []),
        ("the same id with two different verdicts is a conflict", hidden, ["A1"], []),
        ("the same id twice with one verdict is a note, not a conflict", agree, [], ["A1"]),
        ("a header and its separator are not rows", header_only, [], []),
    ]
    fails = 0
    for label, text, want_conflicts, want_repeats in cases:
        c, r = classify(text)
        got_c = [rid for rid, _ in c]
        got_r = [rid for rid, _ in r]
        if got_c != want_conflicts or got_r != want_repeats:
            print("FAIL %s: expected conflicts %r notes %r, got %r and %r"
                  % (label, want_conflicts, want_repeats, got_c, got_r))
            fails += 1
        else:
            print("PASS %s" % label)
    # The verdicts are part of the finding: a conflict must show both cells, or a reader cannot tell which one they
    # were missing. This case is what proves the print is not a bare id.
    c, _ = classify(hidden)
    if c and [v for v, _ in c[0][1]] == ["FAIL", "MANUAL"]:
        print("PASS a conflict prints both verdicts, the hidden one among them")
    else:
        print("FAIL a conflict must print both verdicts, got %r" % (c,))
        fails += 1
    total = len(cases) + 1
    if fails:
        print("row_dup_check self-test: %d of %d case(s) wrong" % (fails, total))
        return 1
    print("row_dup_check self-test: %d of %d cases as expected" % (total, total))
    return 0


def main(argv):
    if "--self-test" in argv:
        return self_test()
    path = "split-out/results.md"
    if "--results" in argv and argv.index("--results") + 1 < len(argv):
        path = argv[argv.index("--results") + 1]
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError as e:
        print("row dup check: cannot read %s: %s" % (path, e), file=sys.stderr)
        return 2
    every = rows(text)
    conflicts, repeats = classify_file(path)
    print("row dup check: %d row(s), %d distinct id(s), %d id(s) with conflicting verdicts, %d id(s) repeated with "
          "the same verdict, in one script's ledger %s"
          % (len(every), len({r[0] for r in every}), len(conflicts), len(repeats), path))
    for rid, cells in conflicts:
        print("  CONFLICT %s carries %d rows with different verdicts; a reader sees only one of them:"
              % (rid, len(cells)))
        for verdict, evidence in cells:
            print("    %-26s %-10s %s" % (rid, verdict, evidence[:200]))
    for rid, cells in repeats:
        print("  note %s carries %d rows with the same verdict (%s); nothing is hidden, so this is not a red"
              % (rid, len(cells), cells[0][0]))
    return 1 if conflicts else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
