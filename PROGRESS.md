# KeyPort progress

Updated: 2026-11-29

**Verified (the real bar): [#########-----------] 44%**

Built but not yet verified by QA: [######--------------] 31%

Verified steps: F03, F04, F05, F09, F10, F11, F15, F16, F18, F19, F21, R01b, R02, R05, R06, R07, R08, R09

Built, waiting for QA: F01, F02, F06, F07, F08, F12, F13, F14, F17, F20, F22, R01a, R03, R04, R10

Not started: R11, R12, R13, R14, R15, R16, R17

QA run 46242639519 (v4.8 on v0.28.1) reported R08 verified: default shortcuts, terminal Ctrl+K, keybindings editor opening, suppression/removal of default Ctrl+S, and QA-confirmed custom binding behavior. The initial custom-binding tab-count assertion failed because tabs are clipped; QA judged behavior correct. v4.8b adds a direct OLDX/status assertion and is queued against the same APK. R09 verified only for local plan/apply/undo; regex `$1`, case toggle, remote replacement, and skip-on-dirty remain partial. F20 settings.json restore failed and stays out of Verified.
