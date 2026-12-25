#!/usr/bin/env bash
# panel_named.inc.sh - the one copy of "which section is the app on", read from the app's own line.
#
# WHY THE DUMP CANNOT ANSWER THIS. The activity bar draws all five section labels - Files, Search, Git, Run, Devices -
# on every screen, and the selected one differs only by a background colour (MainActivity.kt:2431-2448:
# `.background(if (sidebar && sidePanel == p) Pal.sel else Color.Transparent)`). A reader that counted labels would call
# every section open at once, and a reader that looked for a marker would find none.
#
# WHAT ANSWERS IT. The app names the section itself in its window-focus line (MainActivity.kt:7754):
#   window focus=true focus=EDITOR panel=explorer sidebar=1 term=0 dialogs=0 edFocus=true
# and that line fires whenever the window takes focus, which is the moment a picker or a dialog returns - the moment a
# row that just switched panels needs to say where it ended up.
#
# THE ANSWER IS ALWAYS A SENTENCE A CELL CAN CARRY. When the log has no such line the reader says so rather than
# returning nothing: an empty string reads as "no section" and a missing log reads the same, and those are two different
# harness states.
panel_named() { # [$1 = the log file] -> "panel=<section>" or a sentence saying none was named
  local log=${1:-${OUT:-}/logcat-full.txt} p
  p=$(grep -o 'window focus=.*panel=[a-z]*' "$log" 2>/dev/null | tail -1 | sed -n 's/.*panel=\([a-z]*\).*/\1/p')
  if [ -n "$p" ]; then printf 'panel=%s' "$p"; else printf 'the app named no panel in this log (no window focus= line)'; fi
}
