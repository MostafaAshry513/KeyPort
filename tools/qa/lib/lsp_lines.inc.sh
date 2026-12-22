# lsp_lines.inc.sh - the one parser for the app's own LSP lines, so a row and the self-test that proves it read the same way.
#
# WHY A LIBRARY. tools/qa/lsp_witness_selftest.sh parses a committed excerpt of the app's log to prove the shapes; the rows
# parse a live logcat to assert them. Two copies of that parsing would drift the moment the app renamed a field, and the
# self-test would keep passing over a pattern the row no longer used - a check that proves a copy rather than the code.
#
# THE LINES, as the app writes them (build 064c799e, 2026-12-22):
#   op=typedef result=ok caret0=4:0 word=item uri=file:///keyport/local/<uuid>/td.py detail=at=2:7
#   op=status result=said id=highlight.ranges detail=ranges=3 word=Thing
# The uri is virtual, so nothing here pins a path; the numbers belong to the fixture the caller wrote, so nothing here
# asserts one.

lsp_term() { # <text> -> "term=0" or "term=1" from the last layout line, empty when there is none
  printf '%s\n' "$1" | grep -o 'term=[01]' | tail -1
}

lsp_typedefs() { # <text> -> every op=typedef line, in order, one per line
  printf '%s\n' "$1" | grep -o 'op=typedef result=[a-z]* caret0=[0-9]*:[0-9]* word=[^ ]*\( uri=[^ ]*\)\?\( detail=at=[0-9]*:[0-9]*\)\?'
}

lsp_statuses() { # <text> -> every op=status line, in order, one per line
  printf '%s\n' "$1" | grep -o 'op=status result=[a-z]* id=[^ ]*\( detail=[^ ]*\)\?\( word=[^ ]*\)\?'
}

lsp_field() { # <line> <field-name> -> that field's value on the line, empty when it is not there
  printf '%s\n' "$1" | sed -n "s/.*[ ]$2=\([^ ]*\).*/\1/p"
}
