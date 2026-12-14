# rows.inc.sh - the NO-SIGNAL emitter, for a script that writes rows and cannot fail on the ones it could not measure.
#
# WHY THIS FILE EXISTS
#   fold_mc_rows.sh calls resn in its IME-KEYS row and never defines it: nothing in the file or in anything it sources
#   does, so the shell printed command not found, the row was never written, and IME-KEYS has not appeared in a run since
#   a5a2e87 on 8 December. A script cannot borrow a function from a sibling by calling it, and 32 scripts in this tree
#   carry their own copy of this one.
#
# WHERE THE TEXT CAME FROM
#   Verbatim from fling_probe.sh's copy, which is the same four-argument body as the others. fling_probe.sh is the donor
#   because it holds no gate entry, appears in no workflow, and is not in the population the row-only arm is running -
#   the arm's evidence has to describe files that do not change underneath it. stack_restore_rows.sh and
#   merged_flip_rows.sh are deliberately untouched: moving resn out of them would move their hashes and invalidate their
#   gate entries, and the consolidation of all 32 copies is its own batch.
#
# CONTRACT
#   resn ID FEATURE OK EVIDENCE   writes the row with status MANUAL and the evidence prefixed "NO-SIGNAL: ". MANUAL is
#   never a PASS and control_assert does not count it; OK is ignored so a row can swap res and resn without rewriting its
#   argument list. A dead or crashed app is still a FAIL, because that is a measurement.
# CRASH_WHY IS THE READER'S WORD AND A CALLER MAY NOT HAVE SOURCED THE READER. This file puts it in a cell's evidence, so a
# script that sources this emitter without lib/anr.inc.sh would expand an unset name - unassigned_reads_check.py is right
# about that, and the answer is not to make every caller adopt the reader: it is to say here that the name is optional.
CRASH_WHY=${CRASH_WHY:-}
. "$(dirname "${BASH_SOURCE[0]}")/row_cell_text.inc.sh"   # row_flatten: the cells are flattened at assembly

mark_written() { :; }

# A CALLER'S OWN READING OF THE APP AT THE END OF THE ROW GOES INSIDE THE EVIDENCE CELL, not after the row. Four scripts
# invented the same sentence independently - "(app alive at row end: yes/no/unknown)" - and it is a reading rather than
# decoration: a NO-SIGNAL that ends with the app gone is a different finding from one that ends with it running, and without
# it nobody can tell which they are looking at. The default is empty, so the callers that carry no reading write exactly the
# row they wrote before this hook existed; a caller that has one defines resn_note after sourcing this file and its text is
# appended to the reason, inside the cell, where the pipe-delimited row cannot be split by it.
resn_note() { :; }

resn() { local r=MANUAL
  # THE 3-ARGUMENT FORM IS AN ARITY, NOT A GUESS FROM AN EMPTY CELL. Of the copies this emitter replaces, 35 are called as
  # `resn ID FEATURE REASON` - their own third argument is the reason - while this body takes ID FEATURE OK EVIDENCE and
  # ignores OK. Deleting one of those onto this emitter without this line would put the reason in the ignored slot and write
  # "NO-SIGNAL: " with nothing after it: a row that says it measured nothing and will not say why, which is the state the
  # review target for the deletion batch exists to catch. So a missing fourth argument means the third one is the reason,
  # and an empty fourth argument stays an empty evidence cell - the two are told apart by arity, not by emptiness.
  [ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"
  # A DEVICE THAT IS GONE IS NOT AN APP THAT DIED. This ran `alive || r=FAIL` unguarded, so a lost emulator wrote FAIL on a
  # row whose own evidence begins NO-SIGNAL - run 49091197253's shape, still live in the shared writer eight scripts source.
  # It matters more now than when it was found: the exit tail gives a FAIL row the colour over the rows that measured
  # nothing, so an unguarded emitter turning a lost device into a FAIL would make a run that lost its device report a
  # product failure. The app-death and crash checks only run against a device adb can still see, which is what res() in
  # lib/row_cells.inc.sh already does.
  if adb get-state >/dev/null 2>&1; then
    alive || r=FAIL
    if crashed "${ROWLOG:-}"; then r=FAIL
    elif [ "${CRASH_KIND:-}" = nowindow ]; then set -- "$1" "$2" "$3" "$4 [HARNESS: no log window, so the crash check read nothing: ${CRASH_WHY}]"; fi
  fi
  # THE CELLS ARE FLATTENED AT ASSEMBLY, as row_cells' res and resm flatten theirs. This emitter wrote its four cells raw,
  # so a '|' or a newline in a feature or evidence string split the row - and 25 of the copies it replaces flatten. The
  # sanitiser is its own file precisely so this library can have it without inheriting res() and resm().
  row_flatten "$1"; local i=$ROWCELL
  row_flatten "$2"; local f=$ROWCELL
  row_flatten "NO-SIGNAL: $4$(resn_note)"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; mark_written "$1"; row_window_close; }

# THE WINDOW IS CLOSED BY THE EMITTER, so a script cannot write a row and leave the next one looking at the whole log.
. "$(dirname "${BASH_SOURCE[0]}")/row_window.inc.sh"
