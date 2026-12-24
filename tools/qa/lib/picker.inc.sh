#!/usr/bin/env bash
# THE SAF PICKER'S OWN FACTS, IN ONE PLACE, BECAUSE TWO ROWS NOW NEED THEM.
#
# WHY. Two rows open a fixture through the app's Open picker (Ctrl+O): term_run_local_rows.sh to reach the file F5 and the
# Run command act on, term_f5_rows.sh to reach the file F5 runs. Both used to take one dump four seconds after the chord
# and ask a single question - is there a node whose text is the file name - which made "the listing had not arrived yet"
# and "the folder does not contain the file" the same input. Both then wrote a sentence about the editor from a fact about
# the picker.
#
# THE THREE READS ARE THE PICKER'S OWN, NOT A SLEEP LONG ENOUGH TO HOPE WITH:
#   container_save  its confirm id, present only while the picker is open;
#   Files in <folder>  its listing title, present only once a folder has actually rendered;
#   the size cells  what it is showing, so an evidence cell can say how many items were looked at.
#
# A CALLER GETS a predicate, not a verdict. picker_settled polls and returns 1 when the picker never rendered a listing;
# what that means for the row - NO-SIGNAL about the picker, a FAIL about the Open path, or nothing - stays with the row,
# because only the row knows what it was measuring. Exhausting the poll is never retried into a pass.
#
# USAGE
#   . "$(dirname "$0")/lib/picker.inc.sh"
#   picker_settled tl-open || open_failed "the picker never rendered a listing"
#   title=$(picker_title tl-open); n=$(picker_items tl-open)

# THE FOLDER THE FIXTURES LIVE IN, NAMED ONCE. Measured on the emulator, character for character: the root row is
# `Download`, singular, and the listing title once it opens is "Files in Download", also singular. A crumb with the same
# name exists too, but only after you are already inside, which is why a caller taps the row only when picker_in_download
# is false - from outside there is no crumb to hit by mistake. Seven other scripts in this tree tapped `^Downloads$`, plural,
# and swallowed the miss, which is why the wrong label survived as long as it did; they tap `^Download$` now, and this lib
# is where the name lives if the platform renames it again.
PICKER_DOWNLOAD=Download

picker_in_download() { # <dump base> -> 0 when the listing on screen is the Download folder
  [ "$(picker_title "$1")" = "Files in $PICKER_DOWNLOAD" ]
}

picker_title() { # <dump base> -> "Files in Download" and friends, or nothing when no folder has rendered
  grep -o 'text="Files in [^"]*"' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/text="//;s/"$//'
}

picker_items() { # <dump base> -> how many item size cells the listing carries
  grep -o 'text="[0-9.]* [kMG]*B"' "$OUT/$1.xml" 2>/dev/null | wc -l | tr -d ' '
}

picker_screen() { # <dump base> -> the first twelve text nodes, so a refusal can quote the screen it saw
  grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | head -12 | tr '\n' '/'
}

picker_settled() { # <dump base> -> 0 when the picker is up AND a folder listing has rendered; 1 when it never got there
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    dump "$1" >/dev/null 2>&1
    grep -q 'container_save' "$OUT/$1.xml" 2>/dev/null && [ -n "$(picker_title "$1")" ] && return 0
    sleep 1
  done
  return 1
}
