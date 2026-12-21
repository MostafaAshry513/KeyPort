# screen.inc.sh - reading a screen and answering it: one dump as text, the editor's status line, a tap by text, a
# count of what a dump carries.
#
# WHY THIS IS AN INCLUDE. lib/ready.inc.sh's own header names the helpers its cold start expects from the calling
# script - "txt (types text), ctrl (a named key combination), status (the dump's Ln N, Col ...)" - and it calls texts()
# and tapt() on its own paths (dismiss_welcome, the ANR retry). Two drivers defined their own copies of the three, line
# for line, and lib_closure_check found a third that defined none and would have died at ready.inc.sh:97 with "texts:
# command not found" - after the cold start had already been reported as done. One copy, sourced by every driver that
# wants it, is what stops the three from drifting and stops a driver from calling a helper nobody defined.
#
# WHAT IT NEEDS FROM THE DRIVER: $OUT (where the dumps live), and lib/dump.inc.sh for dump_to(), which is the certified
# dump - it deletes the device file and the local copy first, so a failed uiautomator run cannot hand back the previous
# screen. tapt() also uses _anr_tap_text() from lib/anr.inc.sh, so source that first.

# The whole dump's text attributes, one per line. Returns non-zero when the dump could not be certified, and prints
# nothing then: a reader that gets an empty string knows the screen was never read.
screen() { dump_to "$1" || return 1; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }

# The same read under the name lib/ready.inc.sh calls it by. Kept as a name rather than an alias so a driver can see
# in one grep which of its calls the cold start depends on.
texts() { screen "$1"; }

# The editor's status bar: "Ln N, Col M", or empty when the screen has no editor.
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }

# A tap on the first node whose text matches, from a dump taken at this moment. Returns 1 when no node matches, which a
# caller must read as "the thing I meant to tap is not on screen" rather than as a failed tap.
tapt() { # dumpname, ERE
  texts "$1" >/dev/null || return 1
  _anr_tap_text "$OUT/$1.xml" "$2" || return 1
  sleep 1.5; return 0; }

# How many times a pattern appears in captured dump text. `grep -o | wc -l`, never `grep -c`: a dump is one line, so -c
# answers 1 for anything it finds at all, and a count that cannot tell 0 from 1 makes every row that uses it unable to
# fail.
cnt() { printf '%s\n' "$1" | grep -o -- "$2" | wc -l; }
