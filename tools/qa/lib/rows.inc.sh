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
  # CAPTURE, NEVER JUDGE. A row that could not reach its subject has no reading of the feature, so it has nothing to be red
  # about: the verdict stays MANUAL on every path, and what happened to the app goes into the evidence where a reader can see
  # it. This body used to turn a dead app and a crash in the row's window into FAIL, which is the defect caret_rows' resn
  # names from run 48225957126 - five NO-SIGNAL rows became product FAILs about a drawer that never opened - and paste_rows
  # settled the same way. A FAIL whose own evidence begins NO-SIGNAL is a product verdict on a feature nobody measured.
  #
  # IT NEVER STOPS SAYING, which is the other half: the app's state and any crash in this row's window are computed HERE, not
  # left to each caller, because a caller that forgets them turns this row into a silence. The three states are caret_rows'
  # three: alive, gone, and unknown when the row's own dump also failed - a failed pidof is only a death certificate when the
  # screen was readable (run 48167159951 wrote "app not running" about a live process).
  #
  # AND THE CRASH IS STILL CAPTURED FOR THE READER THAT NEEDS IT. crashed() is called on every path so an ANR inside this
  # row's window is seen before ROWLOG moves past it; without that call a NO-SIGNAL row swallows the first ANR of the run and
  # ANR-TRACE then reports "no crash or ANR was seen" in a run whose log carries one.
  local a=yes note=""
  if adb get-state >/dev/null 2>&1; then
    # alive IS GUARDED LIKE THE OTHER TWO READERS, and it matters more than they do: `! alive` on a script that never defined
    # it is a command-not-found that returns true, so an unguarded call would write "app alive at row end: no" - a false death
    # certificate, the worst thing this cell can be wrong about. A script with no alive reader gets the third state instead.
    if ! declare -F alive >/dev/null; then
      a="unknown (no alive reader in this script)"
    elif ! alive; then
      a=no
      if declare -F dump_last_ok >/dev/null && ! dump_last_ok; then a="unknown (pidof failed while the dump was failing)"; fi
    fi
    if declare -F crashed >/dev/null && crashed "${ROWLOG:-}"; then
      note="; a crash was in this row's window"
    elif [ "${CRASH_KIND:-}" = nowindow ]; then
      note="; the crash check had no log window (${CRASH_WHY:-no reason recorded})"
    fi
  else
    a="unknown (the device was gone when this row ended)"
  fi
  row_flatten "$1"; local i=$ROWCELL
  row_flatten "$2"; local f=$ROWCELL
  row_flatten "NO-SIGNAL: $4 (app alive at row end: $a)$note$(resn_note)"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; mark_written "$1"; row_window_close; }

# THE WINDOW IS CLOSED BY THE EMITTER, so a script cannot write a row and leave the next one looking at the whole log.
. "$(dirname "${BASH_SOURCE[0]}")/row_window.inc.sh"
