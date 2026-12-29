# The bar, and how to check it

The bar is one number: the weight of the roadmap steps that a run has PROVEN, out of 100. This is the command that
produces it, and the rule it applies, so the number can be checked by anyone with the tree rather than remembered from
a message.

```
python3 tools/qa/bar_score.py            # the number, the ledger count, and the steps that cannot earn
python3 tools/qa/bar_score.py --steps    # the same arithmetic, one line per step
python3 tools/qa/bar_score.py --self-test
```

At main `857f5ea7` it prints `bar: 5.3 of 100.0  (floor)   ledgers: 24`.

## The rule

A step earns its weight only when there is ONE ledger in which EVERY asserting id of that step reads PASS.

- One run, not the union of all runs. A step whose ids are split across two runs earns nothing: the point is a claim
  about one build measured once.
- A FAIL in the run means the step is not credited from that run, whatever else passed in it.
- A step that declares NO asserting id earns nothing. It is not free. Those steps are printed by name under "cannot
  earn", and that is why the number is a floor rather than a record: the tree cannot yet say what would prove them.

## Inputs, all in the tree

| what | where | read by |
| --- | --- | --- |
| the declaration (which id asserts which clause) | `tools/qa/QA_MATRIX.md` feature rows | `tools/qa/step_map.py` |
| the kind of each row (asserting / manual / control) | `tools/qa/ROW_INDEX.md` | `bar_score.py` |
| the verdicts | `tools/qa/ledgers/<run>.tsv`, one file per run | `bar_score.py` |
| the weights | `ROADMAP.md`'s effort table | `tools/progress.py` |

A ledger is extracted from a run's own artifacts by `tools/qa/ledger_from_artifacts.py`; each file names the product
commit it measured in its header, and a new run is added by landing its extraction, not by editing this tool.

## What the number is not

- It is a FLOOR. Three steps declare no asserting id at `857f5ea7` and earn nothing: `F14c` (no weight in the effort
  table), `R17` (1.8) and `R19` (0.4). `R17` is the owner's own sign-off and `R19` is his phone with a physical
  keyboard, so those two will never be rows; the third is a declaration gap.
- It is not a claim about current main. A ledger names the product commit it measured, and this tool does not walk
  ancestry: a checkout without the repository cannot answer that. Read the product column of the ledgers it counted
  before quoting the number as a figure about a head.
- It is not `tools/progress.py`. That tool scores one certifying run against the certificate and mixes the build it
  names with the build the ledger measured; this one asks whether any single ledger in the tree proves a step, which is
  the question the owner's rule asks. The two numbers are different on purpose and neither should be substituted for
  the other.
