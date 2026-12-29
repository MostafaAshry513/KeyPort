#!/usr/bin/env python3
"""The completion position is clamped only where clamping still names the caret.

jedi raises for a position outside the line it names, the caller turns that into a fallback, and the popup closes -
so completer.py clamped the position into the source. That is right for an off-by-one on the caret's own line and
wrong for a source shorter than the buffer, where the clamped answer belongs to a different line and looks exactly
like a right one. clamp_position carries the decision and answers a reason instead of a position when it cannot.

Run with --sabotage to restore the old policy (always clamp) and check that the refusing cases red.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "app", "src", "main", "python"))
import keyport_lines as kl  # noqa: E402

SABOTAGE = "--sabotage" in sys.argv


def clamp(rows, line, column, source_shorter=False):
    if SABOTAGE:
        rows = rows or [""]
        ln = line if line >= 1 else 1
        if ln > len(rows):
            ln = len(rows)
        col = column if column >= 0 else 0
        return ln, min(col, len(rows[ln - 1])), ""
    return kl.clamp_position(rows, line, column, source_shorter)


CASES = [
    ("a column past the end of the caret's own line still answers", (["a", "b"], 1, 5), True),
    ("one line past the end after a line break is the empty last line", (["a\n"], 2, 0), True),
    ("one line past the end without a line break cannot be this text", (["a"], 2, 0), False),
    ("far past the end cannot be this text", (["a", "b"], 5, 0), False),
    ("a source shorter than the buffer refuses even inside it", (["a", "b"], 1, 0, True), False),
]


def main():
    failed = 0
    for name, args, want_answered in CASES:
        ln, col, why = clamp(*args)
        answered = why == ""
        if answered == want_answered:
            print("  ok   %s -> %s" % (name, (ln, col) if answered else "refused"))
        else:
            print("  FAIL %s -> %s (want %s)" % (name, why or (ln, col), "answered" if want_answered else "refused"))
            failed = 1
    print("clamp_position_selftest: %s" % ("FAILED" if failed else "all cases ok"))
    return failed


if __name__ == "__main__":
    sys.exit(main())
