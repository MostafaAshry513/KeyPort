# ready.inc.sh - the cold-start race, in one place: "the editor has taken a character, and the document is empty".
#
# WHY THIS IS AN INCLUDE. Run 48569875649's R06 block typed 'left' after a cold start and the editor kept 'ft': the two
# leading characters went nowhere. The same row code on the same APK kept all four in run 48550500642, so the loss is the
# fixture typing before the editor accepted input, not the product dropping keys - but a row cannot say that unless it
# has established the precondition first, and a second copy of this wait in another script is how two scripts drift into
# disagreeing about what "ready" means.
#
# WHAT IT NEEDS FROM THE CALLING SCRIPT: txt (types text), ctrl (a named key combination), status (the dump's "Ln N,
# Col M" line) and adb. Every script that runs rows against the editor defines all four.
#
# edready returns 0 once the editor has taken a character AND has been reset to an empty document, 1 when it never did.
# The reset is Ctrl+A then delete; the rows that use this one assert on the buffer they read after it, so a reset that
# did not empty the document shows up in the next read rather than being assumed here.

col() { status "$1" | sed -E 's/.*Col ([0-9]+).*/\1/'; }

edready() { # cold-start race: retry until the editor really accepts a char, then reset to an empty doc
  local i; for i in $(seq 1 12); do txt "a"; [ "$(col edr)" = 2 ] && { ctrl a; adb shell input keyevent 67; sleep 0.5; return 0; }; sleep 1; done; return 1; }
