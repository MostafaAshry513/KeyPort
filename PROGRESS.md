# KeyPort progress

Updated: 2026-12-21

**The bar, computed from declared criteria and a certifying run's own ledger.**

- denominator: 47 steps in ROADMAP.md, weights summing to 100.0 (tools/weights.py's own numbers)
- F03 (1.7 of 100.0): 35 declared clause(s), ledger run 50513339195
    [ ] F03 -> unmeasured: F03=absent
    [ ] MA08 -> unmeasured: MA08=absent
    [x] FO-OPEN -> PASS
    [ ] FO-OPEN-CTL -> no asserting id - controls only
    [x] FO-FILE -> PASS
    [x] KFLOW-OPEN -> PASS
    [x] KFLOW-SAVE -> PASS
    [x] KFLOW-RETURN -> PASS
    [x] KFLOW-GRANT -> PASS
    [ ] PICKER-ONE-LAUNCH -> unmeasured: PICKER-ONE-LAUNCH=absent
    [ ] PICKER-CANCEL-RELEASE -> unmeasured: PICKER-CANCEL-RELEASE=absent
    [ ] PICKER-FILE-CANCEL-RELEASE -> unmeasured: PICKER-FILE-CANCEL-RELEASE=absent
    [ ] PICKER-RESTORE-STRANDED -> unmeasured: PICKER-RESTORE-STRANDED=absent
    [ ] PICKER-URI-OPEN -> unmeasured: PICKER-URI-OPEN=absent
    [ ] PICKER-URI-USE -> unmeasured: PICKER-URI-USE=absent
    [ ] PICKER-URI-ENTER -> unmeasured: PICKER-URI-ENTER=absent
    [ ] R16a-QUICKOPEN -> unmeasured: R16a-QUICKOPEN=absent
    [ ] R16a-QUICKOPEN-1S -> unmeasured: R16a-QUICKOPEN-1S=absent
    [ ] R16a-QUICKOPEN-1S-CTL -> no asserting id - controls only
    [x] AB1 -> PASS
    [x] AB2 -> PASS
    [x] AB3 -> PASS
    [x] AB4 -> PASS
    [x] AB5 -> PASS
    [x] SB1 -> PASS
    [x] SB2 -> PASS
    [x] QP1 -> PASS
    [ ] TREE -> unmeasured: TREE=absent
    [ ] F03-TREE-KB-SHOW -> unmeasured: F03-TREE-KB-SHOW=absent
    [ ] F03-TREE-KB-FOCUS -> unmeasured: F03-TREE-KB-FOCUS=absent
    [ ] F03-TREE-KB-MOVE -> unmeasured: F03-TREE-KB-MOVE=absent
    [ ] F03-TREE-KB-ENTER -> unmeasured: F03-TREE-KB-ENTER=absent
    [ ] F03-TREE-KB-EXPAND -> unmeasured: F03-TREE-KB-EXPAND=absent
    [ ] F03-TREE-KB-HIDE -> unmeasured: F03-TREE-KB-HIDE=absent
    [ ] F03-TREE-KB-CTL -> no asserting id - controls only
    F03: 14 of 35 clauses covered -> 0.0 of 100.0
- R18 (0.9 of 100.0): 8 declared clause(s), ledger run 49155431960
    [x] SUB-OPEN -> PASS
    [x] SUB-SWITCH -> PASS
    [x] SUB-BACK -> PASS
    [x] RD-SWITCH, RD-RESTART -> PASS
    [x] RD-DIRTY -> PASS
    [x] TERM-EXPLICIT -> PASS
    [x] TERM-CONTINUES -> PASS
    [x] TERM-NEWROOT -> PASS
    R18: 8 of 8 clauses covered -> 0.9 of 100.0
- no weight for F17b: 17 declared clause(s) and no weight in the effort table
- no weight for R20: 18 declared clause(s) and no weight in the effort table
- instrument: 0.9 of 100.0 - the weight of steps whose every declared clause has a passing asserting row (R18); R18 was measured on product 4879dcb48dd643851e6eeb28cc0015c757486bb0 (run 49155431960) - not the product this certificate names (ae2c2203), so this total mixes two builds and is not a figure about one
- attested: 0.0 of 100.0 - steps whose every clause is manual-only by declaration and signed by a MANUAL row, no date recorded on this tree (no step declares a manual-only clause, so the category exists and is empty)
- claimed and not re-earned: 19 steps, 48.3 points: F01, F04, F05, F09, F10, F11, F15, F16, F18, F19, F21, R01b, R02, R05, R06, R07, R08, R09, R12
