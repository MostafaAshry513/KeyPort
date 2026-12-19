# KeyPort progress

Updated: 2026-12-19

**The bar, computed from declared criteria and a certifying run's own ledger.**

- denominator: 43 steps in ROADMAP.md, weights summing to 100.0 (tools/weights.py's own numbers)
- F03 (1.8 of 100.0): 6 declared clause(s), ledger run 50513339195
    [x] KFLOW-OPEN -> PASS
    [x] KFLOW-SAVE -> PASS
    [x] KFLOW-RETURN -> PASS
    [x] KFLOW-GRANT -> PASS
    [x] FO-OPEN -> PASS
    [x] FO-FILE -> PASS
    F03: 6 of 6 clauses covered -> 1.8 of 100.0
- R18 (1.0 of 100.0): 8 declared clause(s), ledger run 49155431960
    [x] SUB-OPEN -> PASS
    [x] SUB-SWITCH -> PASS
    [x] SUB-BACK -> PASS
    [x] RD-SWITCH, RD-RESTART -> PASS
    [x] RD-DIRTY -> PASS
    [x] TERM-EXPLICIT -> PASS
    [x] TERM-CONTINUES -> PASS
    [x] TERM-NEWROOT -> PASS
    R18: 8 of 8 clauses covered -> 1.0 of 100.0
- instrument: 2.8 of 100.0 - the weight of steps whose every declared clause has a passing asserting row (F03, R18); R18 was measured on product 4879dcb48dd643851e6eeb28cc0015c757486bb0 (run 49155431960) - not the product this certificate names (ae2c2203), so this total mixes two builds and is not a figure about one
- attested: 0.0 of 100.0 - steps whose every clause is manual-only by declaration and signed by a MANUAL row, no date recorded on this tree (no step declares a manual-only clause, so the category exists and is empty)
- claimed and not re-earned: 19 steps, 52.7 points: F01, F04, F05, F09, F10, F11, F15, F16, F18, F19, F21, R01b, R02, R05, R06, R07, R08, R09, R12
