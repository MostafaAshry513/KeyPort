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
