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
#   resn ID FEATURE OK EVIDENCE   writes the row with status NO-SIGNAL and the evidence prefixed "NO-SIGNAL: ". NO-SIGNAL
#   is never a PASS and control_assert does not count it; OK is ignored so a row can swap res and resn without rewriting
#   its argument list. A dead or crashed app is still a FAIL, because that is a measurement.
# CRASH_WHY IS THE READER'S WORD AND A CALLER MAY NOT HAVE SOURCED THE READER. This file puts it in a cell's evidence, so a
# script that sources this emitter without lib/anr.inc.sh would expand an unset name - unassigned_reads_check.py is right
# about that, and the answer is not to make every caller adopt the reader: it is to say here that the name is optional.
CRASH_WHY=${CRASH_WHY:-}
. "$(dirname "${BASH_SOURCE[0]}")/row_cell_text.inc.sh"   # row_flatten: the cells are flattened at assembly, and mark_written
. "$(dirname "${BASH_SOURCE[0]}")/row_evidence.inc.sh"  # row_evidence_missing: resn may not stand on a file this run never wrote's one no-op

# resn_note() WAS HERE AND HAS NO CALLER. It let a script append its own reading of the app to the evidence; the
# emitter now computes the app's state itself (alive / gone / unknown), which is what the four scripts that had
# invented the sentence by hand needed, and paste_rows - the only caller it ever had - deleted its body onto the
# emitter instead. An unused hook is a guess about the future; if a caller ever needs more than the state, it comes
# back with that caller.

# THE STATUS COLUMN AND THE EVIDENCE PREFIX SAY THE SAME WORD, AND THAT IS THE WHOLE POINT OF THIS EMITTER. It used to
# write MANUAL in the verdict column with "NO-SIGNAL: <token>; ..." at the front of the evidence, and MANUAL already meant
# something else in this tree: a row whose verdict a person has to make from a frame (that is resm, and it is a different
# state - somebody looked and the answer is a judgement). So one word was doing two jobs and the column a reader scans said
# the wrong one: an abstention read as a judgement, which is how a refusal gets quietly accepted a month later. The status
# is now NO-SIGNAL, the prefix is NO-SIGNAL, and the ledger, the aggregate and the gate entry all read the same word.
#
# THE MARKER STAYS, BECAUSE THE COLUMN IS NOT THE ONLY WRITER OF IT. Five scripts and every private copy of this emitter
# still write "| MANUAL |" with the prefix, and ledgers from before this change are full of them, so every reader accepts
# both shapes: a row is a NO-SIGNAL row when its status is NO-SIGNAL or its evidence begins with the marker. The row's
# cause token is the word after the marker, which ledger_collect.py carries as `cause` and an entry records as
# rows.no_signal_token.
#
# A NO-SIGNAL ROW OWES NO PER-ROW REASON, AND THAT IS A CONTRACT RATHER THAN AN OMISSION. A row written here captured
# something and judged nothing, and the person who reads that capture later is the judgement - so there is nothing per row
# to explain. manual_guard.py counts these rows on their own ceiling (no_signal_capable in row_retirements.json) instead of
# asking for an entry each, and it counts them by the EMITTER that writes them, not by the status column, so the move above
# from MANUAL to NO-SIGNAL does not move the population. The manual rows that DO need a reason are the resm ones - a verdict
# a person has to make from a frame - and theirs is in manual_reasons.json, quoted from the cell the row writes.
resn() { local r=NO-SIGNAL
  # THE 3-ARGUMENT FORM IS AN ARITY, NOT A GUESS FROM AN EMPTY CELL. Of the copies this emitter replaces, 35 are called as
  # `resn ID FEATURE REASON` - their own third argument is the reason - while this body takes ID FEATURE OK EVIDENCE and
  # ignores OK. Deleting one of those onto this emitter without this line would put the reason in the ignored slot and write
  # "NO-SIGNAL: " with nothing after it: a row that says it measured nothing and will not say why, which is the state the
  # review target for the deletion batch exists to catch. So a missing fourth argument means the third one is the reason,
  # and an empty fourth argument stays an empty evidence cell - the two are told apart by arity, not by emptiness.
  [ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"
  # A ROW THAT COULD NOT REACH ITS SUBJECT STILL CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Callers pass a bare artifact
  # name in the evidence slot (measured on this tree: 24 of the 35 bare-filename cells are resn calls), and a NO-SIGNAL that
  # names a file nothing wrote reads as "the screen was there and I could not reach it" - a different finding from "the
  # evidence for this row does not exist". The row keeps its verdict and its prefix; the cell gains the marker, and the
  # caller's own sentence stays where it was.
  local ev_marker=""
  if [ "${SABOTAGE_RESN_EVIDENCE:-0}" != 1 ] && ! row_evidence_missing "$4"; then
    ev_marker=" [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty. The row is still NO-SIGNAL: it measured nothing about the feature.]"
  fi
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
  row_flatten "NO-SIGNAL: $4 (app alive at row end: $a)$note$ev_marker"; local e=$ROWCELL
  # THE STDOUT LINE CARRIES THE VERDICT ONCE. It used to be "<id> MANUAL NO-SIGNAL" - the verdict, then the marker
  # saying which state that verdict meant - and now the verdict is the state, so the marker has nothing to add.
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r"; mark_written "$1"; row_window_close; }

# THE WINDOW IS CLOSED BY THE EMITTER, so a script cannot write a row and leave the next one looking at the whole log.
. "$(dirname "${BASH_SOURCE[0]}")/row_window.inc.sh"
