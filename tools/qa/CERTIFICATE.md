# Certificates

Append-only. One entry per certificate, newest last.

**The rule an entry is written by.** An entry is written from that run's own ledgers after its merge, and it names the rows that
run wrote PASS on the build and harness sha it names. A later run never inherits an earlier entry's limits, and an entry is
never edited to cover a row that a later run measured: a row that moves to a new build or a new harness sha gets its own entry
with its own limits. Row ids are cited, never index counts, because ROW_INDEX.md's line numbers move whenever a row script is
edited.

Each entry carries: the date, the run id, the product sha with its build run id, the harness sha, the certified row ids, one
sentence of scope, the limits as bullets, and what the certificate does not cover as bullets.

**How a row's status is decided, so a judge note cannot stand in for a verdict.** A row whose verdict is computed from the dump
is PASS or FAIL, and it may also invite a human look: its cell says "optional look". A row whose claim has no computed verdict is
MANUAL, and its cell says "required judgement". The word REQUIRED never appears in a PASS cell. Run 49132999390 had L7 written as
PASS with "REQUIRED screenshot judgment" in its cell, and what L7 computes is only that KeyPort is in the foreground: it would
have been a PASS with the popup missing, clipped or under the keyboard.

---

## 2026-12-13 - run 49114321897

- Product: `940374620158a1fab4c8365a241dd9e69eb60d4b`, build run `49086083751`
- Harness: `716f170e2899689b51687cf8e94ad43059f5e448` (branch `qa/land-keyboard-flow`)
- Ledgers: `multi-persist_rows.sh`, `multi-bigfile_rows.sh`, `multi-remote_open_probe.sh` from this run
- Certified rows, all PASS in this run: PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT, ENC-ROUNDTRIP,
  REMOTE-SSH

Scope: the app keeps a file's content and a never-saved buffer's text across a process restart, a file larger than the 1 MiB
cap opens as a stated capped preview that refuses an edit and is not rewritten, a line nine screens into a 501-line document
under the cap is reached by keyboard and reported by the status line, a CRLF+BOM file edited by one character and saved is
byte-exact except for that character, and the app opens a shell to the runner - the SSH shell premise REMOTE-SSH measures,
which this certificate covers as a measurement and not as a persistence or large-file claim.

Limits:

- The restore was proven after `am force-stop`, a cold process restart. Neither PERSIST-REOPEN nor PERSIST-UNSAVED covers an
  LMK kill or a death under memory pressure, and the rows do not claim it: their own evidence names `am force-stop`.
- The certificate covers persistence, large-file behaviour and the SSH shell premise, and nothing else. It says nothing about
  rotate, and nothing about the remote list or remote open: REMOTE-LIST and REMOTE-OPEN were NO-SIGNAL in this run.
- PERSIST-KILL-KIND is MANUAL by design and is not a certified row: it is the fact behind the force-stop limit above, and the
  kill it recorded in this run was `am force-stop`.
- The three-counter coverage gate (rows_declared, rows_reached, rows_written) exists in `bigfile_rows.sh` only. The persist and
  probe halves stand on written == declared by inspection of their ledgers, not on a gate they do not have.

Not covered:

- Rotate, background and resume: the F20 rows were not part of this run. They live in `rotate_rows.sh` (group `rotate`) from
  harness `32b3113c` onward.
- Remote list and remote open, both NO-SIGNAL here: Alt+P does not open the remote palette from the terminal, which QA reads as
  the terminal owning every Alt chord by design; the fix is a Ctrl+Shift+R route inside the pane, a separate step.
- Any row not named above, on any sha other than the two this entry names.

---

## 2026-12-13 - run 49126079703

- Product: `940374620158a1fab4c8365a241dd9e69eb60d4b`, build run `49086083751`
- Harness: `ec3c245b1ab5172a272fba16fb87e1efa4757c09` (branch `qa/land-keyboard-flow`)
- Ledgers: `multi-persist_rows.sh`, `multi-bigfile_rows.sh`, `multi-rotate_rows.sh` from this run
- Rows in the merge: 12 - 11 PASS and 1 MANUAL, 0 FAIL. ENV-KVM and ENV-ADB are the run's preconditions, counted in the 11.
- Certified rows, all PASS in this run: PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT, ENC-ROUNDTRIP,
  F20-ROTATE-RESUME, F20-ROTATE-RESUME-TAB. F20-ROTATE-RESUME-TAB-CTL passed as the control that proves the rotate verdict
  refuses a lost cursor, a wrong column and a missing measured column; it certifies the verdict, not the app.

Scope: the app keeps a file's content and a never-saved buffer's text across a process restart; a file larger than the 1 MiB cap
opens as a stated capped preview that refuses an edit and is not rewritten; a line nine screens into a 501-line document under the
cap is reached by keyboard and reported by the status line; a CRLF+BOM file edited by one character and saved is byte-exact except
for that character; and a one-line buffer holding a typed word, rotated 90 degrees to portrait, backgrounded and resumed comes back
with its text and its caret in the column it had - `Ln 1, Col 5` measured before the rotate and after the resume, with `rotation=1`
and 2400x1080 -> 1080x2400 recorded as the proof the screen turned. The run's own preconditions, ENV-KVM and ENV-ADB, are harness
rows, not product rows: they say the device had KVM and adb answered before any row ran.

Limits:

- The restore was proven after `am force-stop`, a cold process restart. PERSIST-REOPEN and PERSIST-UNSAVED do not cover an LMK kill
  or a death under memory pressure, and PERSIST-KILL-KIND (MANUAL by design) is the fact behind this limit: the kill it recorded was
  `am force-stop`.
- The rotate rows ran at gate_walk geometry - 2400x1080 at density 420 on the API 34 emulator. A rotate at another size, density or
  API level is a different claim and needs its own entry.
- Both rotate rows settled on a real draw after their own mark (`drawmarks 3 -> 4` and `7 -> 8`), not on the fallback witness. The
  row accepts either a drawmark or the dump proving the turn; this entry rests on the stronger one.
- The three-counter coverage gate (rows_declared, rows_reached, rows_written) exists in `bigfile_rows.sh` only, and this run's
  coverage was green 4/4/4. The persist and rotate halves stand on written == declared by inspection of their ledgers.

Not covered:

- Remote list and remote open: not part of this run. REMOTE-LIST and REMOTE-OPEN are NO-SIGNAL on a harness cause - the probe called
  an undefined `ctrl`, so Alt+P was never pressed - fixed in `6316323a`, and they are unmeasured until a run measures them.
- The SSH shell premise is not in this entry; it is certified by run 49114321897 above.
- Any row not named above, on any sha other than the two this entry names.

---

## 2026-12-13 - run 49096547463

- Product: `940374620158a1fab4c8365a241dd9e69eb60d4b`, build run `49086083751`
- Harness: `db4908ad59e148242b03170a9be70983b2b47977` (branch `qa/land-keyboard-flow`)
- Ledgers: `multi-subfolder_switch.sh`, `multi-subfolder_back_to_root.sh`, `multi-subfolder_restart_dirty.sh`,
  `multi-term_newroot_explicit.sh` from this run
- Certified rows, all PASS in this run: SUB-OPEN, SUB-SWITCH, SUB-BACK, RD-SWITCH, RD-RESTART, RD-DIRTY, TERM-EXPLICIT,
  TERM-CONTINUES, TERM-NEWROOT

Scope: at 2400x1080 density 420 - the size these four scripts set themselves and record in `geometry.txt`, not a property inherited
from the device, whose own size is 1080x2400 - the app opens a granted folder with taps on its own first-authorization flow, switches
between a subfolder and its root without losing the document, comes back to the root from the subfolder, restores a switch and a
dirty buffer across a restart, and takes explicit terminal input that starts a session in the project root, continues it, and opens a
new root.

Limits:

- The geometry is an input under the scripts' control, and in this run only `subfolder_switch.sh` refused to run when the override
  did not apply (`geometry.txt` must carry `Override size: 2400x1080`, and SUB-OPEN cites that file). The other three wrote
  `geometry.txt` and never read it back; they assert it from the commit after this entry, so a later run's geometry claim is stronger
  than this one's and this entry says so rather than implying it.
- The restore rows were proven after `am force-stop`; RD-RESTART does not cover an LMK kill or a death under memory pressure.
- These nine rows never call `land()` and make no rotation claim. The landscape adjective that once described this step named the
  geometry, not a row, and this entry replaces it with the number.

Not covered:

- Any rotation, layout, or landscape-reflow claim: those are `landscape_rows.sh` rows and are not in this run.
- The persistence, large-file, rotate and SSH rows certified by the two entries above, on their own harness shas.
- Any row not named above, on any sha other than the one this entry names.

Correction, 2026-12-13 19:06 (QA ruling, run 49135269894): TERM-EXPLICIT was certified above on the app's own event-log line,
and that witness cannot carry the claim. The row's feature is that the app says on screen that terminals keep the folder they
started in; `say(id, msg)` sets `statusMsg` and logs the id (MainActivity.kt:312-320), and the only renderer of `statusMsg` is
the status line, drawn only `if (!showTerm && !squeezed)` (:1402-1404). With a terminal open - the only situation that sentence
is about - the status line is not drawn, so the notice never reaches the screen. This entry therefore does not certify
TERM-EXPLICIT: read it as eight step-1 rows (the six folder and root rows plus TERM-CONTINUES and TERM-NEWROOT), not nine. The
row re-earns its place when the product shows the notice and the row asserts it in the dump.

---

## 2026-12-13 - run 49132999390

- Product: `940374620158a1fab4c8365a241dd9e69eb60d4b`, build run `49086083751`
- Harness: `880447194fb86603be8b9a33a7ad21349d826ca1` (branch `qa/land-keyboard-flow`)
- Ledgers: `multi-landscape_rows.sh`, `multi-persist_rows.sh`, `multi-bigfile_rows.sh`, `multi-rotate_rows.sh` from this run
- Rows in the merge: 32 - 23 PASS and 9 MANUAL, 0 FAIL. ENV-KVM and ENV-ADB are the run's preconditions, counted in the 23.
- Certified rows, all PASS in this run: L1A, L1B, L3A, L3B, L3bA, L3bB, L6A, L6B, L8A, L8B, L9A, L9B,
  PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT, ENC-ROUNDTRIP, F20-ROTATE-RESUME,
  F20-ROTATE-RESUME-TAB. F20-ROTATE-RESUME-TAB-CTL passed as the control that proves the rotate verdict refuses a lost
  cursor, a wrong column and a missing measured column; it certifies the verdict, not the app.
- WHAT THE TWO ROTATE ROWS MEASURE, because their captions used to imply more: the in-place config-change path, not a
  restore path. The manifest declares orientation and screenSize in configChanges, so a rotation never recreates the
  activity and no restore branch is ever logged; the row prints the system's own "Config changes=" line as the witness of
  the change and the app's restore branches beside it, and no restore branch is the expected reading rather than a miss.
- The nine MANUAL rows are L2A, L2B, L4A, L4B, L5A, L5B, L7A, L7B and PERSIST-KILL-KIND: L2A, L2B, L5A and L5B carry
  NO-SIGNAL evidence, and L4A, L4B, L7A, L7B and KILL-KIND are judgement rows. L7A and L7B are MANUAL and not PASS: the row's
  verdict is a foreground check, so it says nothing about whether the popup is on screen, and QA ruled it out of the certified
  set for that reason.

Scope: the app's landscape layout holds at two geometries it sets and proves it reached - 2400x1080 at density 420 and
1604x720 at density 280 - with the tab bar, status bar and chrome inside the window and nothing off-screen (L1A chrome 20%,
status bottom 1014 <= 1080; L1B chrome 28%, status bottom 676 <= 720); the palette opens with its input on screen and three
or more result rows at both (L3A 5 rows, L3B 11), and scrolls with the keyboard up while leaving rows out of view (L3bA 3
rows left, L3bB 2); the file tree ends where the app's own layout rule puts it, read from the app's `layout` line and the
tree's measured right edge (L8A w=914dp panel=255dp rail=46, expected 790, measured 772 of 2400; L8B w=917dp panel=256dp,
expected 528, measured 516 of 1604); the soft keyboard is shown with the status line either hidden or inside the top 70% of
the window at both sizes (L6A, L6B); and a document survives a full portrait-landscape-portrait round trip at both sizes, `Ln 15, Col 4` read on
either side (L9A, L9B). Alongside them, on the same build and harness: the persistence, large-file and encoding rows of the
two entries above (PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT, ENC-ROUNDTRIP) and the rotate/resume
rows (F20-ROTATE-RESUME, F20-ROTATE-RESUME-TAB) hold again on this sha.

Limits:

- The harness is `88044719`. The branch tip is `373038c4`, which differs from it by one file and seven lines - a docstring in
  `tools/qa/row_population_check.py` - so the row scripts and the checker's behaviour are identical and this entry names the
  sha the run checked out rather than the tip.
- Geometry is an input the scripts control and now prove: `landscape_rows.sh` sets 2400x1080/420 for pass A and
  720x1604/280 for pass B, refuses when the override does not apply (`geometry.txt` carries `Physical size: 1080x2400 /
  Override size: 2400x1080 / Physical density: 420`), and `land()`/`port()` set a rotation, read the dump's dimensions, and
  flip if the screen did not turn. `paths.txt` keeps the attempts (`land_tried=1 (1080x2400, not landscape)` then
  `land_rotation=0 (2400x1080)`; `port_tried=0 (2400x1080, not portrait)` then `port_rotation=1 (1080x2400)`), and L9A and
  L9B quote the values that produced their screens (`port_rotation=1, land_rotation=0` and `port_rotation=0,
  land_rotation=1`). A layout at another size, density or API level is a different claim and needs its own entry.
- The restore rows were proven after `am force-stop`, a cold process restart. They do not cover an LMK kill or a death under
  memory pressure, and PERSIST-KILL-KIND (MANUAL by design) is the fact behind this limit: the kill it recorded was
  `am force-stop`.
- Four PASS cells also invite a look a human may take - L3A/L3B "judge clipped list, keyboard overlap", L6A/L6B "JUDGE:
  editor area still usable" - and their verdicts do not depend on it: L3 asserts the palette's input node is on screen with at
  least three result rows visible, L6 asserts the IME is shown and the status line hidden or its top under 70% of the height,
  both read from the dump. L4A, L4B, L7A and L7B are MANUAL because there is no computed verdict behind them at all.
- The landscape job's population step reads `20 row(s) written, 0 FAIL` and `row population: 10 of 10 row ids the index
  declares have a row`. Before `88044719` that instrument could not pass on this script at all - it paired the declared
  `L1` with nothing and reddened a green ledger - so an earlier landscape dispatch's red job colour was the checker, not
  the product.

Not covered:

- L2A, L2B, L5A, L5B: NO-SIGNAL in this run. The status line was not on screen for the find bar (top y=0), so the overlap it
  is meant to sit above could not be read, and the caret could not be read after the fold chip tap, so `Ln 5` has no
  measurement behind it.
- L4A and L4B: MANUAL, awaiting the screenshot judgement of pane widths, divider, tab strip per pane and gutter clipping.
- L7A and L7B: MANUAL, and the completion popup's on-screen placement is unmeasured in this run. The row computed a verdict from
  KeyPort being in the foreground and nothing else, so a popup missing, clipped or under the keyboard would still have read PASS.
  It needs a computed verdict - the popup node's bounds inside the editor area and above the keyboard, with at least one
  completion item visible - before it can be certified.
- PERSIST-KILL-KIND is a recorded fact, not a certified row.
- Remote list and remote open, and the subfolder and terminal rows: not part of this run. They are certified, where they are
  certified, by the entries above on their own harness shas.
- Any row not named above, on any sha other than the one this entry names.

---

## 2026-12-13 - run 49135269894

- Product: `940374620158a1fab4c8365a241dd9e69eb60d4b`, build run `49086083751`
- Harness: `28e8b39eb49bb226b7d6f969e2328ba0c3e87742` (branch `qa/land-keyboard-flow`), group `cert2`
- Criteria source for the step this run is measured against: `ROADMAP.md` at `28f45d18` on `feat/open-subfolder`. R18 and R19
  exist only there - the file on `origin/main` (`65eb56bb`) and on this harness branch do not carry them - so a reader who opens
  ROADMAP.md on main will not find the step this entry is about.
- Ledgers: `multi-subfolder_switch.sh`, `multi-subfolder_back_to_root.sh`, `multi-subfolder_restart_dirty.sh`,
  `multi-term_newroot_explicit.sh`, `multi-persist_rows.sh`, `multi-bigfile_rows.sh`, `multi-rotate_rows.sh` from this run
- Rows in the merge: 21 - 20 PASS and 1 MANUAL, 0 FAIL, no NO-SIGNAL row. All ten jobs of the run are success.
- Certified set: 19 PASS rows - 16 product rows, ENV-KVM and ENV-ADB as the run's preconditions, and
  F20-ROTATE-RESUME-TAB-CTL as the control that proves the rotate verdict refuses a lost cursor, a wrong column and a
  missing measured column. The control certifies the verdict, not the app.
- Two rows are not certified and are named under Not covered: PERSIST-KILL-KIND, MANUAL by design, and TERM-EXPLICIT, which
  the ledger wrote PASS and this entry reads as MANUAL for the reason in the first limit below.

Scope: the milestone's step 1 and step 2 hold together in one run on one build. Step 1: the granted folder is opened with taps
on the app's own first-authorization flow (SUB-OPEN); the project root moves to a child folder by keyboard alone (SUB-SWITCH);
from a subfolder the granted root is a keyboard destination in the picker and choosing it moves the project back with no new
grant and no system picker (SUB-BACK); the root moves to the child (RD-SWITCH), is restored with its folder after an
`am force-stop` and a fresh start (RD-RESTART), and a switch is refused while a tab has unsaved edits with the root left
where it was (RD-DIRTY); a command already running in the local shell survives the switch and runs to its end (TERM-CONTINUES:
`DONE` written 46s after the submit, through a switch that took 27s, with every pre-existing shell still present, `143` -> `143`);
and a terminal opened after the switch starts in the child folder (TERM-NEWROOT: `pwd` reads
`/storage/emulated/0/Documents/KpFlow/sub`). Step 2, on the same build and harness: the persistence, large-file, encoding and
rotate/resume rows of the entries above hold again (PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT,
ENC-ROUNDTRIP, F20-ROTATE-RESUME, F20-ROTATE-RESUME-TAB).

This is the first entry that certifies step 2 alongside step 1. What the bar's rule tests is coexistence - that a step's rows
survive being run with the earlier steps - and the one row that failed to hold up here, TERM-EXPLICIT, fails the same way in
step 1's alone run, so it is not an interference effect and it does not weaken the pairing.

Limits:

- TERM-EXPLICIT is not certified, and this is a product finding rather than a row defect. The ledger wrote PASS on the app's own
  event-log line (`id=term.cwd` carrying the sentence) and recorded that the status line text was not in the dump. QA traced the
  reason: `say(id, msg)` sets `statusMsg` and logs the id (MainActivity.kt:312-320), and the only renderer of `statusMsg` is the
  status line, drawn only `if (!showTerm && !squeezed)` (:1402-1404). With a terminal open - the only situation that sentence is
  about - the status line is not drawn, so the notice never reaches the screen. The same defect is recorded as a correction on
  entry 3, where TERM-EXPLICIT was certified on the same witness.
- RD-DIRTY's cell says the same about the refusal text ("the refusal text was no in the dump"), and RD-DIRTY IS NOT CERTIFIED
  HERE. The `id=folder.dirty` witness this line used to cite cannot have come from this branch: the dirty guard and the line it
  emits exist only on aeb98a38 ("switch the project root to a subfolder of the granted tree, by keys"), which lives on
  origin/feat/open-subfolder and is not an ancestor of the tree under test - on this branch openFolder() had no dirty check at
  all, so there was nothing to emit and no row could read a refusal however long it waited. The witness is therefore evidence
  about a tree carrying aeb98a38 and about nothing else; naming it here as a reading of this branch is what made the row look
  measured. aeb98a38 is landed on this branch so the guard exists and the row can measure it; until a run on this branch shows
  the refusal, RD-DIRTY's cell is parked NO-SIGNAL with the cause token control-token-missing and its date, not certified.
- Geometry: 2400x1080 at density 420, set and asserted by all four step-1 scripts. `geometry.txt` is identical in all four
  artifacts - `Physical size: 1080x2400 / Override size: 2400x1080 / Physical density: 420` - and the run's own log shows the
  override applied before the script started (`adb shell wm size 2400x1080; adb shell wm density 420` ... then
  `Override size: 2400x1080`). This entry makes a geometry claim and no rotation claim: none of these nine rows calls `land()`
  or `port()`, and the rotate rows here are F20's background-and-resume pair, not a layout claim at another orientation.
- The restore rows were proven after `am force-stop`, a cold process restart. They do not cover an LMK kill or a death under
  memory pressure, and PERSIST-KILL-KIND (MANUAL by design) is the fact behind this limit: the kill it recorded was
  `am force-stop`.
- WHAT THIS ENTRY DOES NOT DO IS EARN R18. R18's acceptance criteria are the nine step-1 rows, and one of them, TERM-EXPLICIT,
  is not certified here, so the step is not Verified and contributes 0.0 of its 1.0 points: eff = 2 x (1 + 0.2(2-1)) x
  (1 + 0.1(3-1)) = 2.88, weight = 2.88 x 100 / 288.24 = 0.9992, printed 1.0. The guard that hides the notice (`if (!showTerm &&
  !squeezed)`) dates from `63e89999` on 2026-12-02, before every build the bar has ever been computed from, so the notice has
  never been on screen with a terminal open on any build: the mark goes because a criterion was never met, not because work was
  lost, and the gap is one row wide. The denominator is 288.24 over 42 rows, and it is a hand-built number rather than a
  file's total: 284.16 is what `tools/weights.py` sums from `tools/effort.csv`, which holds 40 rows - F01 to F22, R01a,
  R01b, R02 to R17 - and neither R18 nor R19; 288.24 is that 284.16 plus R18's own 2.88 plus 1.20 for R19, and the 1.20
  appears in no file, being inferred from the 0.4 points R19's share comes to. ROADMAP.md prints neither total: it has no
  R18 and no R19 row at all, and the 40 rows it does carry still sum to exactly 100.0 against the 284.16 denominator, so
  the 42 steps as they stand sum to about 101.4. The file does not yet hold the denominator this arithmetic uses, and
  that gap is fixed by putting both new steps into `tools/effort.csv` and into ROADMAP's table and recomputing every
  weight against 288.24 - not by changing a number here.
  CORRECTED AT `2a49009f`: R18 and R19 are in `tools/effort.csv` and in ROADMAP.md's table, every weight is recomputed
  against 288.24, and the 42 rows now sum to 100.0.
- Population, per script, read from each job's own output: subfolder_switch 2 of 2, subfolder_back_to_root 1 of 1,
  subfolder_restart_dirty 3 of 3, term_newroot_explicit 3 of 3, persist_rows 3 of 3, bigfile_rows 4 of 4, rotate_rows 3 of 3 -
  19 declared rows, plus ENV-KVM and ENV-ADB which the workflow writes, which is the 21 in the merge.

Not covered:

- TERM-EXPLICIT: the on-screen notice is not rendered while a terminal is open (the product finding above). The row needs the
  product to show it and the row to assert it in the dump, taken before any further key, because `statusMsg` is cleared on the
  next ACTION_DOWN (:1946). The invariant to match is "Terminals keep the folder they started in".
- PERSIST-KILL-KIND is a recorded fact, not a certified row.
- The landscape rows: certified by entry 4 for run 49132999390 and not part of this run. Two entries never both cover landscape;
  entry 4 is the one that does, and this entry makes no layout claim at either geometry.
- Remote list and remote open, and any other row not named above, on any sha other than the one this entry names.

---

## 2026-12-13 - run 49155431960

- Product: `4879dcb48dd643851e6eeb28cc0015c757486bb0`, build run `49145691289`
- Harness: `137361490ce4593f6523657a91890da2f42e8416` (branch `qa/land-keyboard-flow`), group `cert2`
- Ledgers, per script from this run: `multi-subfolder_switch.sh`, `multi-subfolder_back_to_root.sh`,
  `multi-subfolder_restart_dirty.sh`, `multi-term_newroot_explicit.sh`, `multi-persist_rows.sh`,
  `multi-bigfile_rows.sh`, `multi-rotate_rows.sh`
- Rows in the merge: 21 - 20 PASS and 1 MANUAL, 0 FAIL, no NO-SIGNAL row. All ten jobs of the run are success.
- Certified set: 20 PASS rows - 17 product rows, ENV-KVM and ENV-ADB as the run's preconditions, and
  F20-ROTATE-RESUME-TAB-CTL as the control that certifies the verdict rather than the app. The 17 product rows are
  SUB-OPEN, SUB-SWITCH, SUB-BACK, RD-SWITCH, RD-RESTART, RD-DIRTY, TERM-EXPLICIT, TERM-CONTINUES, TERM-NEWROOT,
  PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT, ENC-ROUNDTRIP, F20-ROTATE-RESUME and
  F20-ROTATE-RESUME-TAB.
- Criteria source for the step this run certifies: `ROADMAP.md` at `28f45d18` on `feat/open-subfolder`. R18 and R19 exist
  only there - not on `origin/main` (`65eb56bb`) and not on this harness branch - so a reader who opens ROADMAP.md on
  main will not find the step this entry is about.

Scope, and the sentence this entry exists for: **R18 is Verified by this run.** R18's acceptance criteria are the nine
step-1 rows; all nine have a passing asserting row in this one ledger, on one build, with step 2's rows in the same
ledger and no FAIL row anywhere in it. R18 therefore earns its 1.0 point and the bar reads 1.0 of 100 - one step of 42,
on a build that exists. The 42 is the table's own population after R18 and R19 entered it at `7c8b341c`; the 41 was
written when the table held 40 steps plus R18 and R19 outside it. The exact share is 0.9992 over the 288.24 denominator (eff 2.88 x 100 / 288.24, printed 1.0);
entry 5 carries that arithmetic in full. Step 1: the granted folder is opened with taps on the app's own first-authorization flow
(SUB-OPEN); the project root moves to a child folder by keyboard alone (SUB-SWITCH); from a subfolder the granted root is
a keyboard destination in the picker and choosing it moves the project back with no new grant and no system picker
(SUB-BACK); the root moves to the child (RD-SWITCH), is restored with its folder after an `am force-stop` and a fresh
start (RD-RESTART), and a switch is refused while a tab has unsaved edits with the root left where it was (RD-DIRTY); a
root switch with a terminal already open says on screen that terminals keep the folder they started in and names the
chord, naming no path for the running shell (TERM-EXPLICIT); a command already running in the local shell survives the
switch and runs to its end (TERM-CONTINUES); and a terminal opened after the switch starts in the child folder
(TERM-NEWROOT). Step 2, in the same run: the persistence, large-file, encoding and rotate/resume rows hold again
(PERSIST-REOPEN, PERSIST-UNSAVED, BIG-CAP, BIG-SCROLL, BIG-NO-EDIT, ENC-ROUNDTRIP, F20-ROTATE-RESUME,
F20-ROTATE-RESUME-TAB).

TERM-EXPLICIT, certified on the screen: one node in `switched.xml` carries both "Terminals keep the folder they started
in" and the chord "Ctrl+Shift+", read from the dump taken after the switch's Enter and before any further key, and it
names no path for the running shell (`notice_verdict=ok`, `notice_on_screen=yes`; the app's own event line reads
`event_line=present` and is corroboration of which site spoke, not the witness). This supersedes entry 5's exclusion of
TERM-EXPLICIT: that run's build had no renderer for a message set while the window was squeezed, the product was fixed across two
commits - `dc01ffba` (the terminal pane draws the message) and `4879dcb4` (a strip above the editor for the squeezed state
where neither the pane nor the status line is up) - and this run is the first to measure the sentence on screen. Entry 3's correction stands as the history of
the earlier witness.

TERM-EXPLICIT RE-READ, 2026-12-14, under a widened rule - and which rule read it: `tools/qa/lib/notice_verdict.py` as of commit
`87b5178e` asks whether the character after the old root continues the
path component, where the rule this entry was certified under asked whether it was a slash. The two rules disagree in both
directions - a path inside the root (`/sdcard/Documents/KpFlow/project`) is now flagged, a sibling that only shares the
prefix (`/sdcard/Documents/KpFlowx`) is not - so the certified row was read again rather than assumed. Against the same
artifact this entry stands on, cited so that a reader who was not there can fetch it and check the bytes: run
49155431960, artifact id `16694047412`, artifact name `multi-term_newroot_explicit.sh`, path inside the archive
`switched.xml`, 16,785 bytes, md5 `79a704481f2a0e64f659abebcbccd94c`. That artifact, that path, those bytes - the notice's
one node in it reads "Terminals keep the folder they started in; Ctrl+Shift+`
opens a new one in /sub": it names `/sub`, not the old root, and carries no `KpFlow` at all. `notice_verdict=ok` under both
rules, so this entry's verdict is unchanged and the widening moved nothing certified. The rule is named here because a
later reader cannot tell from the row's evidence which boundary produced its `ok`.

Limits:

- Geometry: 2400x1080 at density 420, set and asserted by all four step-1 scripts. This entry makes a geometry claim and no
  rotation claim; the rotate rows here are F20's background-and-resume pair, not a layout claim at another orientation.
- The restore rows were proven after `am force-stop`, a cold process restart. They do not cover an LMK kill or a death
  under memory pressure, and PERSIST-KILL-KIND (MANUAL by design) is the fact behind this limit: the kill it recorded was
  `am force-stop`.
- R19 is unmeasured and cannot be measured here: the folder grant made with a finger on the user's phone and every R18 leg
  repeated on a physical Bluetooth keyboard. The emulator has no finger and no keyboard, which is why R19 is its own step
  with its own 0.4 points rather than a split of R18's criteria.
- Both the product (`4879dcb4` on `feat/open-subfolder`) and the criteria (`28f45d18`, same branch) are unmerged. This
  certificate is about a build no release contains yet.
- RD-DIRTY's cell still reads "the refusal text was no in the dump", and on this run that is NOT the row clearing its own
  evidence - it is an absence this entry does not explain. The sequence, from the row's own logcat and the dump's file
  time: the refusal is said at 19:54:16.721; the accessibility dump is taken at 19:54:18.427 (uiautomator launcher at
  :18.427, `dirty-after.xml` written at :24); there is no ACTION_DOWN between the two - the next key, `dpad-key code=66
  action=0`, is at 19:54:20.392, AFTER the dump; there is no later `op=status` line, so no second `say()` replaced the
  sentence; and the last layout line before the dump reads `squeeze=1 term=0`, the state in which the strip above the
  editor is the renderer. So the message was set and the layout was the state in which the strip above the editor is
  the renderer, and the text was still not in the dump. The verdict
  does not read that field - it comes from `folder_dirty_events=1`, no `folder.same`, and the tree still holding
  `inner.py` - so nothing this entry certifies turns on it, but by QA's own test (no key, no later say) this is a
  product-side question and it is recorded as open rather than as a product finding.
  WHICH PRODUCT-SIDE QUESTION IT IS, the row's own log already answers on this run. The `layout ...` line comes from a
  `LaunchedEffect` keyed on the eight geometry values - width, height, side, panel, split, term, squeeze, chrome - and not
  on `statusMsg`, so it re-emits when a new composition launches and does not re-emit for a message-driven recomposition.
  Between the refusal at 19:54:16.721 and the dump there are ZERO such lines; the last one before them is 19:54:05.374
  `squeeze=1 term=0`. So the composition holding the message was the one already live, no activity was recreated (a
  recreation would have launched the effect again and logged), and `statusMsg` - a plain `mutableStateOf` field on the
  activity, not saveable state - was not lost with an instance. That leaves the strip itself: the message set, its own
  condition `squeezed && statusMsg.isNotEmpty()` true, and no node for it in the dump 1.7s later. QA has closed the other
  way out of this paragraph: the strip is not inside the `oneRow`/else chrome branch, so a squeezed landscape window with
  one chrome row does not skip it. The row records neither the layout values nor a dump of the strip, so the next reading
  is what settles why the text did not reach the dump: record both beside `screen_text` and re-read it on the next run.
- Population, read from each leg's own output rather than from the merge, which does not carry these lines:
  subfolder_switch 2 of 2, subfolder_back_to_root 1 of 1, subfolder_restart_dirty 3 of 3, term_newroot_explicit 3 of 3,
  persist_rows 3 of 3, bigfile_rows 4 of 4, rotate_rows 3 of 3 - 19 declared rows, plus ENV-KVM and ENV-ADB which the
  workflow writes, which is the 21 in the merge.
- Not citable, and not cited: run 49140668415 (harness `a980a4c1`) and run 49142011471 (harness `13736149` on product
  `dc01ffba`, TERM-EXPLICIT FAIL). The second is the history of why `4879dcb4` exists; this entry is the run that
  measured.

Not covered:

- The landscape rows: certified by entry 4 for run 49132999390 on harness `88044719`, and not part of this run. This entry
  makes no layout claim at either geometry, and two entries never both cover landscape.
- PERSIST-KILL-KIND is a recorded fact, not a certified row.
- Remote list and remote open, and any other row not named above, on any sha other than the ones this entry names.

---

## 2026-12-14 - run 49273363230

- Product: `0f648853fd774201e8ac6420025cb756e9416342` - the tip of `main` when this run was dispatched, and `origin/main`
  still reads it. Build run `49237876535`.
- Harness: `e7637392300fcd921ad8fcfbc704441d52aab99c` (branch `qa/land-keyboard-flow`).
- The run: 22 jobs, all success, 22m16s (`2026-12-14T11:14:31Z` to `11:36:47Z`), attempt 1. **Fifteen EXPECTED members**,
  which are the fourteen row scripts plus `apk-static` as an inline job (`qa-full-gate.yml:509` at this harness sha, and
  the aggregate's table lists those fifteen in that order). The other jobs are gates on the run and NOT members:
  `gate-entry`, `host-checks`, `self-tests-can-fail`, `one-candidate-or-refusal`, `gate-entry-post`, `aggregate`. A check
  that passes is not a row that measured, and reading them as members would make the gate look like it certified eighteen
  things.
- Ledgers: the fifteen `results-*` artifacts of this run, collected into `tools/qa/ledgers/49273363230.tsv`; the aggregate is
  artifact `16746865855`.
- Certified rows, all PASS in this run: KFLOW-OPEN, KFLOW-SAVE, KFLOW-TERM, KFLOW-RETURN, KFLOW-GRANT.

**F03 is Verified by this run.**

Scope: on one build, a folder and a file are opened with the picker opened inside the project folder from the launch's own
document URI and navigated by injected keys, a keyboard edit and Ctrl+S write exactly the expected bytes to the selected
project file, Ctrl+J returns focus to the editor and a new keystroke lands and saves, and the folder the picker confirmed is
held as a persisted grant so the project and its saved bytes come back after `am force-stop` with no picker. The grant
itself is taps in this run and the row says so.

What the run wrote, counted from the fifteen ledgers rather than from the aggregate: 262 rows - 223 PASS, 39 MANUAL,
0 FAIL. The aggregate's own table agrees row for row (PASS 223, MANUAL 39, every member `OK n of n`). MANUAL and NO-SIGNAL
never roll up to PASS, and the MANUAL column counts a NO-SIGNAL row as well because `resn()` writes one as MANUAL with
"NO-SIGNAL: " at the front of its evidence. (True of the run this certificate describes. `resn()` now writes NO-SIGNAL in
the status column with the same word in the evidence, and the aggregate counts either shape - see lib/rows.inc.sh.)

**Which rows carry weight and which do not.** F03 is the only step on this tree whose Checks cell declares criterion-level
claims that this run's rows answer: four clauses, KFLOW-OPEN, KFLOW-SAVE, KFLOW-RETURN, KFLOW-GRANT, all four PASS. KFLOW-TERM
is a fifth PASS row of the flow script and no clause of F03, so it certifies a row and adds no weight. The other 218 PASS
rows in this run belong to steps whose cells are plain lists of ids (F06 among them, forty ids and no bracket), and a plain
list declares what a row asserts but not which clause of which step it answers - so those rows are certified here as rows and
counted nowhere in the instrument. That is the declaration gap, not a measurement gap, and it is the next thing to close.

Limits:

- Geometry: landscape, the emulator geometry this harness sets and asserts. This entry makes no rotation claim and no
  portrait claim.
- The grant leg was proven after `am force-stop`, a cold process restart. It does not cover an LMK kill or a death under
  memory pressure.
- The persisted grant is evidenced by `restart.xml` and `restart-bytes.txt`, NOT by a `dumpsys` grant record: the query for
  `app.keyport.ide` returned not-found, which is an absence and not a refusal. A reader who wants the grant's own record will
  not find it in this run.
- The End leg of the picker navigation is not cited as a selection frame: the frame taken after End came back byte-identical
  to the one before it, so the selection is evidenced by `opened.xml`, where Enter opened the document the selection was on.
- The open mode is `hybrid` and is named in the gate entry's `mode` field for this member only. **A null `mode` on the other
  thirteen entries is not "unknown mode": it means the mode rule does not apply to that member.** Only the flow script has an
  open mode to declare, and reading a null there as a missing fact would invent a question the harness does not have.
- The population in each gate entry is three numbers and they are not an equality. `written` counts the rows in the results
  file, `declared` counts the ids the index declares, and `matched` counts the declared ids found in the file. The invariants
  are `matched == declared` and `written >= declared`; `written` exceeds `declared` legitimately through control rows and
  nested legs. caret_rows is 34/31 and gate_walk is 28/17 for exactly that reason, and an earlier rule that required
  `written == declared` would have redded both. **Do not "fix" this back to an equality.**
- **WHICH RUN A POPULATION NUMBER BELONGS TO, because the entry's numbers are SOLO numbers and this certificate is a gate.**
  `gate_entry.json`'s entries are written from each member's solo dispatch - gate_walk's `written: 28` is run
  `49258837890`, not this run. This gate ran gate_walk with `GATE_WALK_ONLY`, so `results-gate_walk.sh` in THIS run holds
  **26** rows (15 PASS, 11 MANUAL), and the nested legs its solo run writes are covered here by gap_rows as its own member
  and by W14-REGRESSION in the aggregate. Read an entry's population as the solo's, and the ledger's row count as this
  run's; they answer different questions and neither is wrong.

History this entry depends on and does not inherit from: commit `8c3b79ef` was committed broken - it deleted
`land_open_mode` from the flow script without the library that replaces it, and the entry for it would have passed a check
that never ran the mode. `e2073167` restored it as `tools/qa/lib/land_open_mode.inc.sh` plus the source line, and the closure
walk then resolved thirteen files. The fourteen solo runs and this gate all ran at or after `e2073167`; nothing here rests on
the broken commit.

Not covered:

- Any step other than F03. The 218 PASS rows named above certify rows, not weight, because no step declares them as clauses.
- `gap_rows.sh`'s one NO-SIGNAL row (GAP-FS-REVOKE, MANUAL, `review_by 2027-01-07`, cause `control-token-missing`): the
  run could not read its own probe. That is a harness read failure and it is recorded as a gap in the gate entry, not as
  a product finding.
- `qa_touch.sh`'s one NO-SIGNAL row (TT4, `review_by 2026-12-27`): the run made no tap, because the anchor it derives from
  the status bar and the editor was not readable in one dump. That run's row wrote no cause token (the token landed after
  it, as `no-anchor-node`), so the gate entry records the gap without one and the cause is the declaration's alone.
- The product's behaviour at any sha other than `0f648853`. The harness sha names the scripts, not the app.

---

## 2026-12-14 - run 49389014918

- Product: `0f648853fd774201e8ac6420025cb756e9416342` - the tip of `main` when this run was dispatched, and `origin/main`
  still reads it. Build run `49237876535`.
- Harness: `84592f98d7b395c2c9cf0f54b1b275d112f6fb2c` (branch `qa/land-keyboard-flow`).
- The run: 22 jobs, all success, 21m58s (`2026-12-14T20:47:28Z` to `21:09:26Z`), attempt 1. **Fifteen EXPECTED members**,
  the fourteen row scripts plus `apk-static` as an inline job. The other six jobs are gates on the run and NOT members:
  `gate-entry`, `host-checks`, `self-tests-can-fail`, `one-candidate-or-refusal`, `gate-entry-post`, `aggregate`.
- Ledgers: the fifteen `results-*` artifacts of this run, collected into `tools/qa/ledgers/49389014918.tsv`; the aggregate
  is artifact `16810780510`.
- Certified rows, all PASS in this run: KFLOW-OPEN, KFLOW-SAVE, KFLOW-TERM, KFLOW-RETURN, KFLOW-GRANT.

**F03 is Verified by this run.**

**The headline is 1.8 of 100.0 on `0f648853`, F03 alone.** `tools/progress.py` prints 2.8 of 100.0, and that figure has to
be written out in full wherever it appears: 2.8 **including R18, whose product `4879dcb4` is not an ancestor of `main` and
is not on the build anyone installs**. A bare "2.8" would be a number that counts a step measured on a product the phone
does not run.

**What this certificate buys is a newer harness, not a point.** F03 was already certified at harness `e7637392` by run
49273363230; this run certifies the same four clauses at `84592f98`. The bar reads 1.8 on this product before and after.

What is new here, and it is about the instrument rather than the score: this is the first certificate whose gate entries
are the bytes the gate measured. `gate-entry-post` reads "14 fresh, 0 re-certified by this run, 0 stale, 0 unreadable, 0
deferred, 0 with no evidence in run 49389014918". The entries were refreshed from run 49382005346's own ledgers in commit
`84592f98`, so no entry in this tree was re-certified by the run that also measured it.

Scope: on one build, a folder and a file are opened with the picker opened inside the project folder from the launch's own
document URI and navigated by injected keys, a keyboard edit and Ctrl+S write exactly the expected bytes to the selected
project file, Ctrl+J returns focus to the editor and a new keystroke lands and saves, and the folder the picker confirmed
is held as a persisted grant so the project and its saved bytes come back after `am force-stop` with no picker. The grant
itself is taps in this run and the row says so.

What the run wrote, counted from the fifteen ledgers rather than from the aggregate: 262 rows - 223 PASS, 39 MANUAL, 0
FAIL. The aggregate's own table agrees row for row (PASS 223, MANUAL 39, every member `OK n of n`). MANUAL and NO-SIGNAL
never roll up to PASS, and the MANUAL column counts a NO-SIGNAL row as well because `resn()` writes one as MANUAL with
"NO-SIGNAL: " at the front of its evidence. (True of the run this certificate describes. `resn()` now writes NO-SIGNAL in
the status column with the same word in the evidence, and the aggregate counts either shape - see lib/rows.inc.sh.)

**Which rows carry weight and which do not.** F03 is the only step on this tree whose Checks cell declares criterion-level
claims that this run's rows answer: four clauses, KFLOW-OPEN, KFLOW-SAVE, KFLOW-RETURN, KFLOW-GRANT, all four PASS.
KFLOW-TERM is a fifth PASS row of the flow script and no clause of F03, so it certifies a row and adds no weight. The other
218 PASS rows belong to steps whose cells are plain lists of ids and no brackets, and a plain list declares what a row
asserts but not which clause of which step it answers - so those rows are certified here as rows and counted nowhere in the
instrument. That is the declaration gap, not a measurement gap.

Limits:

- Geometry: landscape 2400x1080 at density 420, set and asserted by the flow script itself - `geometry.txt` in the
  artifact reads `Physical size: 1080x2400 / Override size: 2400x1080 / Physical density: 420`. This entry makes no
  rotation claim and no portrait claim.
- The grant leg was proven after `am force-stop`, a cold process restart (`restart.xml`, `restart-bytes.txt`). It does not
  cover an LMK kill or a death under memory pressure.
- The persisted grant is evidenced by `restart.xml` and `restart-bytes.txt`, not by a `dumpsys` grant record.
- The open mode is `hybrid` and is named in the gate entry's `mode` field for this member only. **A null `mode` on the other
  thirteen entries is not "unknown mode":** only the flow script has an open mode to declare.
- The population in each gate entry is three numbers and they are not an equality: `written` counts the rows in the results
  file, `declared` counts the ids the index declares, `matched` counts the declared ids found in the file. The invariants
  are `matched == declared` and `written >= declared`. caret_rows is 34/31 and gate_walk is 28/17 for that reason. **Do not
  "fix" this back to an equality.**
- The entry populations are solo numbers and this certificate is a gate: gate_walk ran with `GATE_WALK_ONLY` here, so
  `results-gate_walk.sh` holds 15 rows (15 PASS) against the entry's 28. Read an entry's population as its solo run's, and
  the ledger's row count as this run's.
- `gap_rows.sh`'s one NO-SIGNAL row (GAP-FS-REVOKE, MANUAL, `review_by 2027-01-07`): the row could not read its own probe
  and it names the cause `control-token-missing`. Its evidence says fs-cat2 is empty with the control token arriving 0
  times, and the app's pid after the revoke is 12179 while the two shells this run started are 8408 and 10376 - a revoke
  that restarts the app leaves a process that has never opened a shell. The row refuses correctly, the empty-fs-cat2
  branch has carried that token since 0aedcb12, and the gate entry records it as of this commit. The earlier note here
  said the naming was held on a branch and not in this tree; it was not, and the entry says what the run said now.

Not covered:

- Any step other than F03. The 218 PASS rows named above certify rows, not weight, because no step declares them as clauses.
- The 19 steps whose ROADMAP status is verified and which no run on this tree has re-earned: 52.7 points, claimed and not
  counted.
- Any row on any sha other than the ones this entry names.

## 2026-12-15 - solos 49419415745 (gap_rows) and 49416643732 (gate_walk) on harness 3f7686f8

- Product: `0f648853fd774201e8ac6420025cb756e9416342`, build run `49237876535`. Both runs say it themselves: "build guard:
  build run 49237876535 is 0f648853fd774201e8ac6420025cb756e9416342".
- Harness: `3f7686f80e85940dd8c69a1cf0d5e473126a44cd`, the head sha of both dispatches (qa-multi, one rows job each).
- The runs: gap_rows 49419415745, 18m58s (`23:26:55Z` to `23:45:53Z`); gate_walk 49416643732, 68m59s (`23:10:59Z` to
  `00:19:58Z`). Both success, both merges green, one rows job each.
- Ledgers: `tools/qa/ledgers/49419415745.tsv` (30 rows) and `tools/qa/ledgers/49416643732.tsv` (28 rows), written by
  `ledger_from_artifacts.py --dir --run --harness` from the runs' own downloaded artifacts. qa-multi names its artifacts
  `multi-<script>` and `multi-results`, which `--fetch` does not read, and this is the first pair of ledgers written that
  way: the `--dir` branch now names the build, the build run and the harness instead of leaving them empty.

Rows these runs wrote PASS on this product and this harness:

- gap_rows, 30 written, 24 PASS, 0 FAIL, 0 rows on retry: GAP-WELCOME-CLOSE, GAP-SETTINGS-FULLSCREEN, GAP-THEME-APPWIDE,
  GAP-SPLIT-NONTEXT, GAP-FLING, GAP-FLING-TWICE, GAP-FLING-MIDGLIDE, GAP-FLING-DRAG, GAP-APK-ABI, GAP-LINE-JOIN,
  GAP-PTY-IME, GAP-TERM-BASIC, GAP-WELCOME-RELAUNCH-CLOSED, GAP-WELCOME-RELAUNCH-NEVER, GAP-WELCOME-RELAUNCH-REENABLE,
  GAP-FS-MANIFEST, GAP-FS-PROMPT, GAP-FS-PROMPT-ONCE, GAP-FS-DENIED, GAP-FS-PORT-BANNER-WRAP, GAP-FS-PORT-OVERLAP,
  GAP-FS-PORT-F13, GAP-FS-PALETTE, GAP-FS-READ.
- gate_walk, 28 written, 17 PASS, 0 FAIL: W01-NODES, W02-NODES, W03-NODES, W04-NODES, W05-NODES, W06-NODES, W07-NODES,
  W08-THEME-PIXELS, W08-SETTINGS-CLOSED, W10-BANNER-IME, W10-PTY-NONEWLINE, W11-TERMINAL-CLOSED, W11-NODES,
  W12-EDITOR-FOCUS, W12-ARABIC-SAVED, W13-GAP-ROWS, W14-REGRESSION.

Scope: two gate entries, gap_rows.sh and gate_walk.sh, move onto this harness's bytes and are refreshed from these runs,
and the shell guard's header rule was measured on a device rather than argued - GAP-TERM-BASIC PASS on a live shell where
the pane-prefix rule returned a false NO-SIGNAL on harness 2f4e7219.

Limits:

- This is not a full gate. qa-multi runs one rows script per dispatch, so this pair says nothing about the other twelve
  members on this harness; their entries still rest on run 49382005346 at `d474c4cf`.
- W14-REGRESSION is a nested-ledger claim, not eight dispatches: eight scripts ran inside gate_walk's own job
  (qa_touch 72/0, bracket_rows 12/0, bar_clipboard_rows 10/0, pal_rail_rows 3/0, merged_flip_rows 8/0, pty_rows 15/0,
  arabic_ime_rows 4/0, tablet_rows 11/0, all 0 FAIL) and it is the only evidence in this pair for those scripts on this
  build.
- Eleven gate_walk rows are MANUAL frames a person judges: W01, W02, W03, W04, W05, W06, W07, W08, W10, W11, W12. This
  entry records that the frames exist, not that they look right.
- Six gap_rows rows did not pass: GAP-FS-PROMPT-PORT and GAP-FS-DENIED-PORT are portrait frames to judge; and
  GAP-FS-REVOKE is declared, not measured.
- GAP-FS-PORT-NOTERM, GAP-FS-LAND-PANES and GAP-FS-BANNER-GRANTED now assert: each is one res whose ok is the number
  the row computes, and the "green on the ship as well" note travels in the row's evidence instead of holding the verdict
  at MANUAL. They are the same measurements as before, so a run that was green on them is green on them now, and a run
  that was red is red.
- GAP-FS-REVOKE, whole: "NO-SIGNAL: cause: no terminal header or pane in the dump; the terminal header read '' and the
  pane node '' in rev-shell-3.xml; the app after the revoke is pid 11894, and a revoke can restart it - a process that
  has never opened the terminal has no shell to read with". `review_by` stays 2026-12-21.
- The bar does not move. The product bytes are `0f648853` before and after, so the headline stays **1.8 of 100.0 on
  `0f648853`, F03 alone**. This entry certifies harness bytes, not a point.

What this does not cover:

- The dump-existence defect in `shell_assert`: this run's revoke dump exists (20,930 bytes, a real `app.keyport.ide`
  dump, rotation 0), so the missing-dump path was not exercised here and the fix is still owed.
- The cause-token allowance, the announcement-red readability change and the `RETRY_PASS` init: none of the three is in
  this tree.
- The provisioning red that preceded this pair: run 49416639886 died preparing the Google APIs x86_64 system image
  ("Premature EOF"), the emulator never booted, gap_rows never started and `split-out/` was never created. It wrote no
  row, and nothing here rests on it.

**Note on this entry's closure, added the same day before any gate ran on this harness.** The two entries this entry
refreshed were SHORT of the closures their scripts read on three trees before it, and the correction is worth recording
because the first account of it named one tree. Measured with `git log --diff-filter=A` for each lib,
`git show <rev>:tools/qa/gap_rows.sh | grep -c 'shell_assert.inc.sh\|vline_retry.inc.sh'` for the source lines, and
`git show <rev>:tools/qa/gate_entry.json` for what the entry recorded at the same commit:

| tree | gap_rows.sh source lines | entry's recorded sources | names either lib |
| --- | --- | --- | --- |
| 84592f98 (the refresh this entry's predecessor came from) | 0 | 11 | no |
| e83784a6 (adds vline_retry.inc.sh) | 2 | 11 | no |
| 2f4e7219 (adds shell_assert.inc.sh) | 4 | 11 | no |
| 3f7686f8 | 4 | 11 | no |
| 18d96603 (this refresh) | 4 | 13 | yes |

So the window is e83784a6 through 3f7686f8, three trees, not 3f7686f8 alone. No gate ran on any of the three, and the
two solo gate_walk runs that did run there (49402225579 on e83784a6, 49407285835 on 2f4e7219) minted no entry, so no
certified row in this certificate rests on a short closure. Run 8b83c5b5, whose gate measured d474c4cf, is outside the
window and is not tainted.

**Correction to the note above, added the same night: the window is four trees, and seven runs were dispatched inside
it.** Two numbers in the note I wrote an hour earlier were wrong, and both errors are mine.

The window is `e83784a6`, `2f4e7219`, `6693ce50`, `3f7686f8`. I omitted `6693ce50`, which sits between `2f4e7219` and
`3f7686f8` (merge-base both ways) and at which both entries were short. Re-derived at each commit by
`gate_entry_check.sources_at_commit` against `git show <rev>:tools/qa/gate_entry.json`:

| tree | recorded gap_rows / gate_walk | derived | short |
| --- | --- | --- | --- |
| e83784a6 | 11 / 19 | 12 / 20 | yes |
| 2f4e7219 | 11 / 19 | 13 / 21 | yes |
| 6693ce50 | 11 / 19 | 13 / 21 | yes |
| 3f7686f8 | 11 / 19 | 13 / 21 | yes |
| 18d96603 | 13 / 21 | 13 / 21 | no |

And seven runs were dispatched inside those windows, not two: 49402220340 and 49402225579 on `e83784a6`; 49407280567 and
49407285835 on `2f4e7219`; 49416639886, 49416643732 and 49419415745 on `3f7686f8`. The conclusion the note drew is
unchanged and was confirmed: of the seven, only 49416643732 and 49419415745 produced rows, they minted no entry, and
they are the two runs this certificate's refreshed entries name - so no certified row rests on a short closure. Run
8b83c5b5 measured `d474c4cf`, before the window opened, and is not tainted.

**Where the run-to-tree mapping in the note above came from.** The table derives each tree's recorded and derived
closure from the repository, and that part is reproducible. The sentence listing seven runs inside the window is a
different kind of claim: only two of the seven can be checked from this tree - 49416643732 and 49419415745 each name
harness 3f7686f8 in the header of their own ledger, `tools/qa/ledgers/49416643732.tsv` and
`tools/qa/ledgers/49419415745.tsv`. The other five (49402220340, 49402225579, 49407280567, 49407285835, 49416639886)
have no ledger in this tree; their harness assignment comes from the dispatch record and the branch history at the time
they ran, not from a file a reader can open. Stated as fact without that clause it would be a filename standing in for a
reference, which is the same defect the rest of this cycle has been removing.

## 2026-12-15 - solos 49454120566 (pal_rail_rows) and 49454123985 (gate_walk) on harness 6a77cd04

These are the two runs the `pal_rail_rows.sh` and `gate_walk.sh` entries now name. Both were dispatched as solo rows
jobs on `6a77cd04d1fe7950d81c0f70a558cf8aecb933e6`, against product `0f648853fd774201e8ac6420025cb756e9416342` (build run
49237876535, app tree `332fa165`). Counts read from each run's own `results.md`, not from an aggregate column:

| run | script | rows | PASS | MANUAL | FAIL | NO-SIGNAL | ledger |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 49454120566 | pal_rail_rows.sh | 3 | 3 | 0 | 0 | 0 | tools/qa/ledgers/49454120566.tsv |
| 49454123985 | gate_walk.sh | 28 | 17 | 11 | 0 | 0 | tools/qa/ledgers/49454123985.tsv |

Both ledgers are written by `tools/qa/ledger_from_artifacts.py --dir <artifact dir> --out <ledger>`, so a reader can
regenerate them from the artifacts rather than trusting this table. The eleven MANUAL rows in gate_walk are the
screenshot-evidence rows W01-W08, W10-W12; no cell begins `NO-SIGNAL`, which is why the entry records no gap.

**No gate row moved.** This refresh changes which run each entry cites, the derived sources closure at the harness
commit, the script hashes, and adds the rows blocks; the gate still reads 13 scripts passed with no gap and 1 passed
with a named gap (`gap_rows.sh` / GAP-FS-REVOKE, review by 2026-12-18). The bar is unchanged: 1.8 on `0f648853`, and
this is regression coverage, not a certificate. `entry_fields_check.py` reports 0 problems and 0 stale entries;
`gate_entry_check.py` reports all 14 gate scripts have an entry that holds.

## 2026-12-16 - R18 on main: runs 49758005916 and 49758022188 on harness 452a0068

The first R18 dispatch whose product is the product branch. Both runs name product
`6c3ce1855ce65a01eba064e58ba6d895ef1a8588` (build run 49757279374, which finished success) and harness
`452a00686802a33de3eb6dcf9f7689c0e8d7273b`. `6c3ce185` is the merge of `feat/open-subfolder` (133f6e2c) and the fixer's
`fix/keyport` (73a14cb6, 8800d052): "File: Open Subfolder" in the palette, `folder.dirty` from `switchRoot`, and `term.notice`
logged at MainActivity.kt:2900 with `termNotice` rendered through `termNotice.ifEmpty { statusMsg }` at :1292.

Counts read from each job's own output:

| run | script | rows | PASS | MANUAL | FAIL | clause rows |
| --- | --- | --- | --- | --- | --- | --- |
| 49758005916 | subfolder_switch.sh | 2 | 2 | 0 | 0 | SUB-OPEN, SUB-SWITCH |
| 49758005916 | subfolder_back_to_root.sh | 1 | 1 | 0 | 0 | SUB-BACK |
| 49758005916 | term_newroot_explicit.sh | 3 | 3 | 0 | 0 | TERM-EXPLICIT, TERM-CONTINUES, TERM-NEWROOT |
| 49758005916 | subfolder_restart_dirty.sh | 3 | 2 | 0 | 1 | RD-SWITCH, RD-RESTART; RD-DIRTY FAIL |
| 49758022188 | persist_rows.sh | 3 | 2 | 1 | 0 | extra coverage, no clause |

**AMENDED TWICE THE SAME DAY: the bar is 2.8 of 100.0 on `6c3ce185` - F03 1.8 + R18 1.0.** Nine of R18's nine step-1 rows
are certified in ONE run on a build of the product branch, and that run's own aggregate is green:

| clause row | run | harness | verdict |
| --- | --- | --- | --- |
| SUB-OPEN, SUB-SWITCH, SUB-BACK | 49784837780 | debb884a | PASS, PASS, PASS |
| RD-SWITCH, RD-RESTART, RD-DIRTY | 49784837780 | debb884a | PASS, PASS, PASS |
| TERM-EXPLICIT, TERM-CONTINUES, TERM-NEWROOT | 49784837780 | debb884a | PASS, PASS, PASS |

The run names product `6c3ce185` and build run 49757279374 in its own `results.md` header rather than leaving it to the
dispatch inputs, and its jobs read success one by one: build-guard, prep, all four rows jobs, merge. The merge job's needle
witness reads 0 red - 46 needles judged against 20 dump names, 18 naming another app and 18 of those naming it - with its
self-test at 17 passed and 0 failed.

Footnote, and it is history rather than the citation: the nine rows were first proven across three runs, 49758005916
(SUB-OPEN, SUB-SWITCH, SUB-BACK), 49767842446 (RD-SWITCH, RD-RESTART, RD-DIRTY) and 49775774692 (the three TERM rows). Two
of those aggregates were red at the time - 49758005916 on the RD-DIRTY harness defect and 49767842446 on a merge job that had
not yet been repaired - which is why the citation above is one run and not three.

RD-DIRTY is the clause that could not be proven before the merge and now is: the app logged `id=folder.dirty`, no
`folder.same`, and `inner.py` was still in the tree - a refusal with the root unmoved.

THE MERGE JOB'S DISPOSITION, because the first nine-row run was red there. In 49772918185 all three TERM rows passed and the
merge job redded on the needle witness: `RED term_newroot_explicit.sh:242 needle 'ALLOW' names
com.google.android.documentsui, not this app, and carries no package= or resource-id=`, while the same step's summary printed
`0 red` and exited 1. Two defects, both in the harness, neither in a row's assertion about the product: the needle asked
another app's dialog for a bare word, and the summary counter left that class of red out of its own count. The needle now asks
for `package="com.google.android.documentsui"` (c52ea85a), the counter counts what it prints (d984035b), and the re-run
49775774692 is green job by job - build-guard, prep, rows, merge. So the nine verdicts stand, and they stand on a run whose
aggregate agrees with them. The run this entry cites is 49784837780, dispatched on the harness that carries both repairs
(`debb884a`: the picker guard asks for the folder row rather than the picker's package, and the needle witness accepts a bare
needle only when the dump itself is proven to be another app's window), and it is green at every level: nine rows PASS, merge
PASS, aggregate success.

WHAT TERM-EXPLICIT PROVES AND WHAT IT DOES NOT. It proves the notice reaches the screen: one node in `switched.xml` carries
both "Terminals keep the folder they started in" and the chord "Ctrl+Shift+", read from the dump taken after the switch's
Enter and before any further key, and it names no path for the running shell. It does NOT prove the notice outlives the next
key, because the row dumps before the key - so the fixer's `termNotice` (8800d052) is unproven by any row today, and a row
that dumps after one further keystroke is what would prove it.

This is regression coverage, not a certificate: the nine step-1 rows are one step of 43, and the other 42 are where the
remaining 98.2 points are.

---

## 2026-12-16 - run 49804973384 (landscape and dirty) on main

- Product: `8b588c1f77ae735cc78279b45b4b4fff8c80fe8d`, build run `49803043832`
- Harness: `b9054fc2f875f7036c69a0ad6916b77608d25a79` (branch `qa/land-keyboard-flow`)
- Ledgers: `multi-landscape_rows.sh` and `multi-subfolder_restart_dirty.sh` from this run; each names the product sha, the
  build run and the harness in its own header
- Certified rows, all PASS in this run: L1A, L2A, L3A, L3bA, L5A, L6A, L7A, L8A, L9A, L1B, L2B, L3B, L3bB, L5B, L6B, L7B,
  L8B, L9B, L6C, RD-SWITCH, RD-RESTART, RD-DIRTY - twenty landscape rows and three dirty rows
- MANUAL, and so not certified: L4A and L4B, the split-view rows whose whole claim is a screenshot judgement

Scope: at three geometries the app draws its editor status line before the soft keyboard is raised and still draws it with
the keyboard up, with its top under 70% of the height - L6A y=328 of 1080 on both sides, L6B 550 then 219 of 720, L6C 1068
then 523 of 1200, hidden=0 in all three; the find bar does not overlap that line (L2A find bottom 317 against status top 328,
L2B 543 against 550); and the project root moves to the child folder, is restored after `am force-stop`, and a switch is
refused while a tab holds unsaved edits with the root left where it was (RD-SWITCH, RD-RESTART, RD-DIRTY).

Limits:

- L6A's before and after tops are the same y (328), so the row proves the line stayed drawn and under the ceiling; it does
  not prove it moved, nor that the editor was squeezed by any particular amount. L6B and L6C do move (550 to 219, 1068 to
  523), so the squeeze itself is witnessed at those two geometries.
- RD-DIRTY's refusal is read from the app's own `id=folder.dirty` event carrying the refusal sentence, with no
  `id=folder.same`, plus the status node's text and bounds in the strip dump; the row does not claim the refusal was the only
  thing on that screen.
- The two MANUAL rows are uncovered by construction: nothing in this entry says the split view renders correctly at either
  geometry, and the certificate must not be read as covering them.
- The landscape row dismisses the keyboard it raises with Esc, and the row asserts the screen it reads is KeyPort's own before
  reading anything from it; a run that found another app's window there would be NO-SIGNAL, not a verdict either way.

Not covered: any geometry other than 2400x1080, 1604x720 and 2000x1200, and every row the two scripts do not declare.

---

## 2026-12-16 - run 49869397705 (the eleven) on 6b1a6a2e

- Product: `6b1a6a2e2799d52b622c5ce02d3f612b8527936d` (pre-rewrite sha; tree-identical today at `322d10bf`), build run
  `49845460744`
- Harness: `ef5f5133527fd49134eb70175fbfae8a9fd4da23` (branch `qa/land-keyboard-flow`)
- Ledgers: `multi-run_f01_f22.sh` and `multi-caret_rows.sh` from this run; each names the product sha, the build run and the
  harness in its own header
- Every job in the run is green, including the merge job, which now refuses when a rows leg is not: this is the first
  eleven-certifying run where the aggregate could not have called itself green over a red leg
- Declared population: 50 ids across the two ledgers - 46 scoring and 4 control-only (F04-FIND-REQUERY-TAB-CTL,
  F04-GOTO-TAB-CTL, F10-FONT-CTL, F10-WRAP-CTL, which satisfy no clause)
- All 50 have a row in this run and all 50 are PASS: F04 8, F09 5, F10 11, F11 3, F15 3, F16 1, F18 2, F19 4, F21 2, R01B 9,
  R09 2. `run_f01_f22.sh` wrote 111 rows, 107 PASS and 4 MANUAL with no FAIL; the four are the three ANR instrument rows
  (ANR-STALL, ANR-INDUCE, ANR-TRACE - each NO-SIGNAL, each bought by its own `# no-signal allowed:` line to 2026-12-20) and
  R01-SAF-12MB-TEXT, whose evidence is a screenshot by design

Where the certified tree lives: this run certified product `6b1a6a2e`, and that tree is now on `main`. `fix/keyport` was
fast-forwarded into `main` on 2026-12-16 (`931b7554d902` -> `49c799a87dfda6`, no merge commit, no new sha invented), so
`main` is `49c799a8` with tree `81563ebf0e57` - the same tree this entry cites. The identity rewrite earlier the same
evening moved `main` `8b588c1f` -> `931b7554` -> `49c799a8` with its tree unchanged at every step, so the shas in this
certificate and the shas in the history are one lineage rather than two unrelated numbers.

Points, derived from ROADMAP's effort table rather than from row arithmetic: F04 1.4 + F09 1.4 + F10 1.4 + F11 1.4 +
F15 1.4 + F16 1.0 + F18 0.7 + F19 1.5 + F21 0.3 + R09 1.4 + R01b 1.5 = 13.4 of 100. With the 2.8 already certified on
6c3ce185 (F03 1.8 and R18 1.0, run 49784837780), the bar is 16.2 of 100 measured on product `6b1a6a2e`.

What the R01B rows measure, and why it took three attempts: both rows now name the surface they read - the editor, a
read-only tab truncated at the cap, with "read-only, first 1 of 14 MB" as the evidence the cap applied - and the reading is
the editor's own status line. The first attempt looked for a viewer header that is never composed for a text file, because
openUri caps the read at 1 MB and only routes a binary to the viewer; the second named the absent field honestly and
measured nothing. A certificate that says what its rows measure is worth more than one that only says they passed.

Scope: find, replace and go-to-line including a tab opened with Ctrl+N; find in files; the line commands, wrap, zoom and
font steps with their controls; diagnostics and the Problems list; snippets with tab stops; the markdown preview; bracket
jump and outline; charset, BOM and line-ending round trips byte for byte; the emulator's ABI and log lines; replace in
files with undo restoring the file exactly; and the 12 MB file, which is a truncated read-only editor tab rather than a
viewer tab, with Ctrl+G landing at "Ln 5000, Col 1" and two Page Downs moving the status line 5000 to 5038.

The merged ledger, and what it does and does not carry: `multi-results.md` is the union of the three legs and is 153 rows
over 147 distinct ids (ENV-KVM and ENV-ADB appear once per leg, MULTI five times), 145 PASS and 8 MANUAL. The 8 are the
four in the run_f01_f22 leg named above plus COLD-TYPE-NOWAIT and three MULTI rows, so a reader holding only the union sees
8 and needs this line to reconcile it. The union has no `Tested build:` line of its own while both legs do - it starts at the
table header - and that is the first live instance of the merge-side provenance gap the report-only provenance check names.
The population claim here is the check's, not the ledger's: all three MULTI rows read "this ledger makes no population
claim for this script", so "50 of 50" rests on row_population_check (106 of 106 for run_f01_f22.sh, 31 of 31 for
caret_rows.sh) and on QA's own cross-read of the merged table, not on anything the union asserts about itself.

Two ids the population check named and the index does carry: F19-CRLF and F19-LF are declared by f19_pair.inc.sh, which
run_f01_f22.sh sources, and ROW_INDEX lists both under that file (ROW_INDEX.md:397-410). The check printed "written that
the index does not carry" because it parses one script and not the include it sources; the line was the defect, not the
index, and it is fixed in row_population_check.py. Both ids are among the eleven's F19 rows and both PASS here.

Limits:

- The ALL row's crash evidence is pid equality across the monkey stream (27711 before, 27711 after) plus one live app
  process at the end. This image prints `PID:` and not `Process:`, so the row cannot name the pids it ran under and names no
  removal line either way: a crash-and-relaunch inside the stream would still have to change that pid, but the row does not
  read the log for one.
- The three ANR rows measured nothing in this run and their declarations say so to 2026-12-20; this certificate does not
  claim the ANR defect is covered, only that the rows around it were judged.
- The eleven's rows are the product reading here; nothing in this entry covers the matrix's 12 NO-SIGNAL cases per screen,
  which name an overlay the case itself dispatched.
- A truncated tab's dump carries no document text, so the 12 MB rows read the status line and the app's own key log, not the
  document's contents.
- `fc2a9889`, the tip of `fix/keyport`, differs from the certified `6b1a6a2e` only in comments - it corrects BigViewer's
  stale class doc and changes no code - which is why the certified binary is the one the tip produces.

Not covered: every row the two scripts do not declare, and every step outside the eleven.

---

## 2026-12-19 - run 50513339195

- Product: `ae2c2203e918202b3bec9e413c9ec1cb58697238` - the tip of `main` when this run was dispatched. Build run
  `49926223227`.
- Harness: `9d335966687fee17a0fe7cbe2940eddd74d838e0` (branch `qa/land-keyboard-flow`).
- The run: `KeyPort full gate`, dispatched 2026-12-19T16:49:42Z, all jobs success.
- Ledger: `tools/qa/ledgers/50513339195.tsv`, written from this run's own artifacts by
  `tools/qa/ledger_from_artifacts.py --fetch 50513339195`: the sixteen `results-*` artifacts (fifteen row scripts plus
  `apk-static`), 276 rows - 237 PASS, 38 MANUAL, 1 NO-SIGNAL. The file is reproducible from the run, which is the point:
  the first copy of it was written into a worktree and never committed, and a `git reset --hard` of mine destroyed it.
  This one is generated by the command above, so the next reader can regenerate it rather than trust it.
- Certified rows, all PASS in this run: KFLOW-OPEN, KFLOW-SAVE, KFLOW-RETURN, KFLOW-GRANT, FO-OPEN, FO-FILE.

**F03 is Verified by this run.**

**The headline is 1.8 of 100.0 on `ae2c2203`, F03 alone.** `tools/progress.py` prints a larger total that also counts R18,
whose product `4879dcb4` is not an ancestor of `main` and is not on the build anyone installs; that total mixes two
builds and is not a figure about one.

**What this run certifies is the pre-merge tree.** It measured harness `9d335966` with product `ae2c2203`. The harness
branch then merged `main` at `ae2c2203` so that a build from the branch carries the product everyone installs; the merged
tree is a different harness and needs its own certifying run before its rows are counted again. Until that run exists,
1.8 is what this ledger says about this build, not a claim about the merged one.
