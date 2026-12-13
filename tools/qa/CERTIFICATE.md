# Certificates

Append-only. One entry per certificate, newest last.

**The rule an entry is written by.** An entry is written from that run's own ledgers after its merge, and it names the rows that
run wrote PASS on the build and harness sha it names. A later run never inherits an earlier entry's limits, and an entry is
never edited to cover a row that a later run measured: a row that moves to a new build or a new harness sha gets its own entry
with its own limits. Row ids are cited, never index counts, because ROW_INDEX.md's line numbers move whenever a row script is
edited.

Each entry carries: the date, the run id, the product sha with its build run id, the harness sha, the certified row ids, one
sentence of scope, the limits as bullets, and what the certificate does not cover as bullets.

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
