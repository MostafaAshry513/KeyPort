# split.inc.sh - the one document read and the two split verdicts that BOTH run_f01_f22.sh and caret_rows.sh use.
#
# WHY THIS FILE EXISTS. The split rows moved to caret_rows.sh, but R06-SPLIT-MIRROR-TAB stayed behind, and it
# reads the buffer through buf() and judges through r06_typed_ok and r06_mirror_ok - the same three, with the same
# reasons written above them. A copy in each file would be the duplicate these rows exist to prevent: buf() is the
# read that keeps the FIRST CodeEditor node and drops the " ||| " separator, and a second copy that forgot the
# separator would report a document change on every pane toggle.
#
# CONTRACT
#   buf DUMPNAME                      the document text on that screen, first CodeEditor node only
#   r06_mirror_ok N                   the verdict for N occurrences of the typed word: 1 needs one per pane
#   r06_typed_ok PROBED BUF WORD      1 the word is whole, 0 it lost characters, 2 the fixture never reached it

# R06 split panes (Ctrl+\ toggle, Ctrl+1/Ctrl+2 focus)
# THE ROW STARTS FROM A CLEARED APP AND READS THE BUFFER WHOLE. In run 48340840561 R06-SPLIT-MIRROR redded on a buffer it
# had not read: the F20-HOTEXIT-TAB row above leaves an untitled tab holding 'unsaved_text' (F20DIAG: docLen=12 restored
# after that row's restart), `fresh` force-stops and restarts without clearing app data so the hot-exit restore hands that
# tab to this row, and the old precondition was `texts | grep -c left`, a substring test the word 'left' inside a longer
# buffer satisfies. Its FAIL (status Ln 1, Col 12) was about inheriting another row's text, not about the split. So the
# row now starts from `fresh clear` - a state it owns - and compares the buffer itself: anything but exactly 'left' and it
# reports NO-SIGNAL, because a missing 'leftxx' would then be about the typing before the split, not about the split.
# THE ROW'S CLAIM IS "IN BOTH", SO ONE OCCURRENCE IS NOT ENOUGH. MIR counts 'leftxx' across the CodeEditor nodes in the
# split dump, one per pane that shows the text, and this verdict returned 1 for any count of one or more - so a dump with
# the text in a single pane passed a row whose subject is that the left pane's typing shows in both. The control row below
# asserted that same threshold (1 -> 1), so the row and its control agreed with each other and neither could fail on the
# defect the row exists for. Two panes, two occurrences; the certifying run's ledger reads 2, so this keeps that verdict.
r06_mirror_ok() { [ "${1:-0}" -ge 2 ] && echo 1 || echo 0; }   # $1 = occurrences of 'leftxx' in the split dump

# ONE DOCUMENT READ FOR THIS WHOLE BLOCK. editor_text prints the text of every CodeEditor node joined with ' ||| ', so a
# split screen reads '<doc> ||| <doc>' and a single pane reads '<doc>'. Two reads of the same document therefore differ by
# the separator alone whenever the pane count changes between them - which is exactly what R06-UNDO's guard compared in
# run 48569875649, when a stripped UB0 ('yzftxx') was set against a raw BUFZ ('yzftxx ||| yzftxx') and the row reported a
# document change that never happened. Every document read below goes through buf(), which keeps the FIRST CodeEditor
# node - the document - and drops the separator and the second pane's copy. The raw dump is still what MIR counts,
# because how many panes show the text is the question mirroring asks.
buf() { editor_text "$1" | sed 's/ *|||.*//'; }

r06_typed_ok() { # $1 = 1 when the editor took a probe character, $2 = the buffer read after the word, $3 = the word
  # THE FIXTURE IS NOT ALLOWED TO BLAME THE PRODUCT. Until the editor has taken a character, a short buffer says the row
  # typed into an editor that was not listening yet - the cold-start race - and the same row code on the same APK kept
  # every character on another run. Once a probe has landed, a short buffer is the product's.
  [ "${1:-0}" = 1 ] || { echo 2; return; }        # no probe: the fixture's timing, not the product's typing
  [ -n "${2:-}" ] || { echo 2; return; }          # nothing read: the dump, not the typing
  [ "$2" = "$3" ] && echo 1 || echo 0
}
