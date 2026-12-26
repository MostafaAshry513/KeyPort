# This branch is a history, not a record of the current tree

`tools/qa/ledger.jsonl` here is written by `.github/workflows/qa-ledger.yml`, which collects **completed runs once a
night at 02:23 UTC** and appends one JSON line per row per run. It is not written by the runs themselves.

- The newest record here is dated **2026-12-26T08:46:48Z** (run 51921195494), out of 68989 records.
- **Nothing on this branch is current state.** A run's own artifact - the `results.md` it uploaded - is the record of
  that run. Read that for a verdict; read this for a history.
- Today's runs are not here until tonight's collection, so a verdict read from this file can be up to a day old.
- Red runs are collected exactly like green ones: the collector selects completed runs and never looks at the
  conclusion, so a failure sits in this history beside its successes.
