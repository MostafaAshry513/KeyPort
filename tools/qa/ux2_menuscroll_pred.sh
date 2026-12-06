#!/usr/bin/env bash
# The UX2-MENUSCROLL verdict, as a pure function of what the dumps say, so a self-test can run it on
# evidence whose answer is known. Sourced by ux2_rows.sh and by ux2_menuscroll_selftest.sh.
# Usage: menuscroll_ok MENU_OPENED VIEW_ITEMS TERMINAL_ITEMS TERMINAL_LABEL_ONSCREEN -> prints 1 or 0
#
# The bar draws eleven group labels and the open group's dropdown draws its command labels, all as Text
# nodes, so the dump has them: "View: Toggle Word Wrap" only exists while View is the open group, and
# "Terminal: New Terminal" only while Terminal is. That is what makes the two Right-arrow steps measurable
# without pixels - the open group is named by its own items, not by a colour or a coordinate.
#
# MENU_OPENED is the precondition, and it is checked first because a bar where F10 opened nothing would
# otherwise pass the whole thing: no items from any group, which is also what "the group I asked for did not
# open" looks like. The caller emits the precondition failure as its own row, not as a FAIL of this one.
menuscroll_ok() { # menu-opened view-items terminal-items label-onscreen
  [ "$1" -ge 1 ] 2>/dev/null || return 1
  [ "$2" -ge 1 ] 2>/dev/null || return 1
  [ "$3" -ge 1 ] 2>/dev/null || return 1
  [ "$4" = 1 ] || return 1
  return 0
}
