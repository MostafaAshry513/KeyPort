#!/usr/bin/env python3
"""The plain res/resn/resm copies shrink on a budget, and the budget has a date.

WHY. emitter_shadow_baseline.txt counts the pairs that SHADOW a provider library; the rest are plain copies - a script that
defines its own res, resn or resm without sourcing the library that provides it. They were left "to the deletion batch",
and the batch was paused, and a paused batch becomes permanent: 112 pairs in 64 files on 16 December. So the batch is a
budget, recorded in plain_emitter_copies_baseline.txt with its own numbers, and this is the reader that makes those numbers decide
something instead of describing.

WHAT IT ENFORCES, all four read off the file itself:
  - the header states start date, start count, a weekly budget and an empty-by date;
  - the list is not behind the budget: the count must be at or below start minus budget per whole week since start;
  - the empty-by date with copies left reds;
  - every entry carries a review-by date (`Allowance until YYYY-MM-DD`, control_assert's rule), so a file the batch has not
    reached is looked at again instead of riding along, and a date that has passed reds.
WHAT IT DOES NOT: a file edited without changing its copies keeps its entry. The budget is the pressure there.

USAGE
  plain_copies_check.py [--check] [--list]
  plain_copies_check.py --self-test
"""
import argparse
import datetime
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
from control_assert import allowance_until  # noqa: E402
import carried_red  # noqa: E402  - the carried-red reader both ratchet checks share

BASELINE = os.path.join(HERE, "plain_emitter_copies_baseline.txt")
# The host_all subject name, which is the key the carried list uses.
SUBJECT = "plain emitter copies on a budget"
PROVIDERS = {"lib/row_cells.inc.sh", "lib/rows.inc.sh"}
DEF_RE = re.compile(r'^(res|resn|resm)\(\)', re.M)
RATCHET_RE = re.compile(r"^#\s*ratchet:\s*start (\d{4}-\d{2}-\d{2}) copies (\d+) budget (\d+) files/week empty-by "
                        r"(\d{4}-\d{2}-\d{2})")


def scan(root):
    """{file: [emitters]} for every copy outside the two provider libraries."""
    qa = os.path.join(root, "tools", "qa")
    out = {}
    for dirpath, dirnames, files in os.walk(qa):
        dirnames[:] = [d for d in dirnames if d not in ("__pycache__", "qa-out", "pty-out")]
        for f in sorted(files):
            if not f.endswith(".sh"):
                continue
            rel = os.path.relpath(os.path.join(dirpath, f), qa)
            if rel in PROVIDERS:
                continue
            body = open(os.path.join(dirpath, f), errors="replace").read()
            hits = [m.group(1) for m in DEF_RE.finditer(body)]
            if hits:
                out[rel] = hits
    return out


def load_baseline(path=BASELINE):
    """(entries {file: line}, ratchet dict or None)."""
    entries, ratchet = {}, None
    if not os.path.isfile(path):
        return entries, ratchet
    for line in open(path, errors="replace"):
        s = line.strip()
        if s.startswith("#"):
            m = RATCHET_RE.match(s)
            if m:
                ratchet = {"start": datetime.date.fromisoformat(m.group(1)), "copies": int(m.group(2)),
                           "budget": int(m.group(3)), "empty_by": datetime.date.fromisoformat(m.group(4))}
            continue
        if not s:
            continue
        entries[s.split()[0]] = s
    return entries, ratchet


def problems(found, entries, ratchet, today=None):
    today = today or datetime.date.today()
    out = []
    if ratchet is None:
        return ["plain_emitter_copies_baseline.txt states no `# ratchet: start <date> copies <n> budget <k> files/week empty-by "
                "<date>` header, so the list has no rate and no date and nothing here can say whether it is keeping up"]
    total = len(found)
    weeks = max(0, (today - ratchet["start"]).days // 7)
    # A LIST CANNOT HOLD FEWER THAN NO COPIES, AND THE ARITHMETIC USED TO ASK FOR IT. Fourteen days after a start of
    # 1 at 5 a week the budget read "must be at -4 or below", so a list that had converted its last copy was red for
    # being empty. Zero is the floor: an empty list has kept up with any rate.
    allowed = max(0, ratchet["copies"] - ratchet["budget"] * weeks)
    if total > allowed:
        out.append("the budget is behind: %d week(s) after %s at %d file(s)/week the list must be at %d or below and it "
                   "holds %d - one file leaving is not progress, the budget is" % (weeks, ratchet["start"],
                                                                                  ratchet["budget"], allowed, total))
    if today >= ratchet["empty_by"] and total:
        out.append("the budget's date has arrived: the list had to be empty by %s and holds %d file(s)"
                   % (ratchet["empty_by"], total))
    for f in sorted(found):
        if f not in entries:
            out.append("%s defines %s and has no entry: a new copy is a new line, reviewed"
                       % (f, ", ".join(sorted(set(found[f])))))
    for f in sorted(entries):
        if f not in found:
            out.append("%s is in the baseline and defines no res/resn/resm: delete its line, the list may only shrink" % f)
            continue
        until = allowance_until(entries[f])
        if until is None:
            out.append("%s: its entry carries no review-by date - write `Allowance until YYYY-MM-DD` on the line, so a "
                       "file the batch has not reached is looked at again" % f)
        elif datetime.date.fromisoformat(until) < today:
            out.append("%s: its entry's review-by date %s has passed - convert it or re-affirm the reason with a new date"
                       % (f, until))
    return out


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(HERE)))
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    found = scan(a.root)
    if a.list:
        for f, hits in sorted(found.items()):
            print("%-34s %d copy(ies): %s" % (f, len(hits), ", ".join(hits)))
        return 0
    entries, ratchet = load_baseline()
    probs = problems(found, entries, ratchet)
    if probs:
        # THE CHECK ITSELF SAYS WHEN ITS RED IS A CARRIED DEBT. See tools/qa/carried_red.py for why this is not an
        # allow-list beside the checks: the subject that decided the verdict is the subject that reports it, and the
        # carry is strict by number, by reason, and in both directions, so a new failure here cannot ride behind it.
        ok, sentence = carried_red.decision(SUBJECT, probs, carried_red.numbers_from(probs))
        if ok:
            for p in probs:
                print(p)
            print(sentence)
            return 0
        if sentence:
            print(sentence)
    for p in probs:
        print("::error file=tools/qa/plain_emitter_copies_baseline.txt::%s" % p)
    if probs:
        print("plain copies: %d file(s), %d problem(s)" % (len(found), len(probs)))
        return 1
    print("plain copies: %d file(s) with a copy, every one a dated line in the baseline; on budget" % len(found))
    return 0


def self_test():
    import tempfile
    cases = []

    def case(name, ok):
        cases.append((name, ok))

    def tree(body="res() { :; }\n"):
        d = tempfile.mkdtemp(prefix="plaincopies-")
        os.makedirs(os.path.join(d, "tools", "qa"))
        open(os.path.join(d, "tools", "qa", "a_rows.sh"), "w").write(body)
        return d

    hdr = "# ratchet: start 2026-12-16 copies 1 budget 5 files/week empty-by 2099-01-01\n"
    d = tree()
    case("a copy with no entry reds", any("has no entry" in p for p in problems(scan(d), {}, {"start": datetime.date(2026, 12, 16), "copies": 1, "budget": 5, "empty_by": datetime.date(2099, 1, 1)}, today=datetime.date(2026, 12, 16))))
    case("a dated entry on budget is green", problems(scan(d), {"a_rows.sh": "a_rows.sh 1  # not reached - Allowance until 2099-01-01"},
                                                    {"start": datetime.date(2026, 12, 16), "copies": 1, "budget": 5, "empty_by": datetime.date(2099, 1, 1)}, today=datetime.date(2026, 12, 16)) == [])
    case("an undated entry reds", any("no review-by date" in p for p in problems(scan(d), {"a_rows.sh": "a_rows.sh 1  # not reached"},
                                                                                 {"start": datetime.date(2026, 12, 16), "copies": 1, "budget": 5, "empty_by": datetime.date(2099, 1, 1)}, today=datetime.date(2026, 12, 16))))
    case("an entry whose file has no copy reds", any("delete its line" in p for p in problems({}, {"b_rows.sh": "b_rows.sh 1  # x - Allowance until 2099-01-01"},
                                                                                              {"start": datetime.date(2026, 12, 16), "copies": 1, "budget": 5, "empty_by": datetime.date(2099, 1, 1)}, today=datetime.date(2026, 12, 16))))
    # TWO WEEKS AFTER A START OF 3 FILES AT 5 A WEEK, one file left is behind: the calendar is part of the rule.
    case("a list behind its budget reds", any("budget is behind" in p for p in problems(scan(d), {"a_rows.sh": "a_rows.sh 1  # x - Allowance until 2099-01-01"},
                                                                                          {"start": datetime.date(2026, 12, 2), "copies": 3, "budget": 5, "empty_by": datetime.date(2099, 1, 1)})))
    # THE CARRY IS A VERDICT, SO IT IS TESTED IN BOTH DIRECTIONS AND AGAINST ITS OWN NUMBERS. A carry that matched only
    # the reason would let a growing overrun ride behind an old name, and a carry that matched only the number would let
    # a second, unrelated failure in the same check through - the two ways a "carried" verdict can be a lie.
    import carried_red as _cr
    _carry = tempfile.mktemp(prefix="carry-")
    open(_carry, "w").write("plain emitter copies on a budget\t64 against 59\tthe budget is behind\n")
    _f = ["the budget is behind: 1 week(s) after 2026-12-16 at 5 file(s)/week the list must be at 59 or below and it "
          "holds 64 - one file leaving is not progress, the budget is"]
    case("a carried overrun at its own numbers is carried", _cr.decision(SUBJECT, _f, "64 against 59", _carry)[0])
    case("a bigger overrun is not carried", not _cr.decision(SUBJECT, _f, "70 against 59", _carry)[0])
    case("a second, unrelated failure in the same check is not carried",
         not _cr.decision(SUBJECT, _f + ["a_rows.sh: its entry's review-by date 2026-01-01 has passed - convert it"],
                          "64 against 59", _carry)[0])
    case("a finding the carry does not name is not carried",
         not _cr.decision(SUBJECT, ["something else entirely"], "64 against 59", _carry)[0])
    os.unlink(_carry)

    case("a date that has passed with copies left reds", any("date has arrived" in p for p in problems(scan(d), {"a_rows.sh": "a_rows.sh 1  # x - Allowance until 2099-01-01"},
                                                                                                           {"start": datetime.date(2026, 12, 16), "copies": 1, "budget": 5, "empty_by": datetime.date(2026, 12, 17)}, today=datetime.date(2026, 12, 18))))
    case("no ratchet header reds", any("states no" in p for p in problems(scan(d), {}, None)))
    ok = True
    for name, passed in cases:
        print(("PASS " if passed else "FAIL ") + name)
        ok = ok and passed
    print("plain copies self-test: %d of %d as expected" % (sum(1 for _, p in cases if p), len(cases)))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
