# WHICH FILE THIS IS: loaded by nothing - it is a reconciliation note, not a baseline.
# Not lib_closure_baseline.txt (lib_closure_check.py). Two files this close by name is how a person hunting a line in the wrong one is told the entry is not
# there, which reads as a stale line somebody already removed. Measured 2026-12-29.
# lib_closure_baseline: what the narrowing removed, and what survived

The check counted five things as calls that are not calls. This is the reconciliation for the commit that
narrowed it: every dropped baseline line is assigned a class, the classes sum to the drop, and the survivors
are the new baseline. The numbers are produced by the run, not typed.

| | count |
| --- | --- |
| baseline lines before | 448 |
| findings the narrowed rule produces | 50 |
| dropped | 398 |

## Dropped, by class

| class | lines |
| --- | --- |
| external command | 251 |
| assignment | 96 |
| optional hook the lib tests for | 39 |
| case label | 12 |
| **total** | **398** |

## Survived, by helper

| helper | findings |
| --- | --- |
| `status` | 18 |
| `tapt` | 11 |
| `texts` | 9 |
| `txt` | 6 |
| `ctrl` | 5 |
| `line` | 1 |

These stay as debt, and one is still a false positive worth naming rather than hiding:
`term_verified.inc.sh` calls `line` inside an awk program (`{ line[NR] = $0 }` at :62), and this reader
skips heredoc bodies but not awk program text. 49 real, 1 not, recorded so the next narrowing starts from a
number rather than a claim.

## The arm this was done for

`tools/qa/anr_rows.sh` produced seven findings under the old rule and produces none under this one, with no
baseline line: two were `sleep`, and the rest were `v=$(...)`, `bad=0`, `local ... why`, a string argument
`ok`, a case label `ok)` and the `declare -F`-guarded `hidekb`.
