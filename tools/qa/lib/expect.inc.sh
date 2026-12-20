#!/usr/bin/env bash
# Named conditions, each of which fails on its own, and the FIRST one that did not hold is what a row reports.
#
# WHY THIS EXISTS. Three times in one night an assertion in lsp_rename_cross_rows.sh could not fail, and each time for the
# same shape: a complaint was appended to a string and the string was then tested for something else. The symbol half of a
# caret check appended " with no symbol under the caret" to CARET and then matched CARET against "Ln 3"*, which the
# appended text does not change - so the row renamed the wrong word and its CONTROL row passed, a false PASS produced by a
# check that was never looking. A row that needs to know four things gets four conditions here, each with a name, and the
# row reports the first that is false. A complaint cannot be absorbed by a test that is not looking at it.
#
# USAGE
#   . lib/expect.inc.sh
#   WHY=$(first_failure "the caret is on line 3 of app.py" "$LINE_OK" \
#                       "'greet' is the symbol under the caret" "$SYM_OK")
#   [ -z "$WHY" ] || { resn ROW "..." "NO-SIGNAL: $WHY"; exit 0; }
#
# A condition is true when it is exactly "1". Anything else - empty, 0, yes, a sentence - is false, because the failure
# this file exists to prevent is a condition that quietly evaluated to something nobody tested for.

first_failure() { # name1 cond1 [name2 cond2 ...] -> prints the first failing name, or nothing
  while [ "$#" -gt 1 ]; do
    [ "$2" = "1" ] || { printf '%s' "$1"; return 0; }
    shift 2
  done
  printf ''
  return 0
}

# THE SELF-TEST IS A SCRIPT, NOT A FUNCTION HERE (tools/qa/expect_selftest.sh). Defined inside this lib it put check(), bad()
# and ok() into every driver's closure as undefined calls - lib_closure_check read the fixture's own helpers as production
# calls from lsp_rename_cross_rows.sh. A lib defines what it exports and nothing else.
