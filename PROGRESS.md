# KeyPort progress

Updated: 2026-11-29

**Verified (the real bar): [#########-----------] 43%**

Built but not yet verified by QA: [#######-------------] 33%

Verified steps: F03, F04, F05, F09, F10, F11, F15, F16, F18, F19, F21, R01b, R02, R05, R06, R07, R08

Built, waiting for QA: F01, F02, F06, F07, F08, F12, F13, F14, F17, F20, F22, R01a, R03, R04, R09, R10

Not started: R11, R12, R13, R14, R15, R16, R17

Coverage note, QA run 46239739273: F06, F08 and F17 remain partial because this run did not cover their full acceptance criteria (host-key pinning/resize; every palette command; live settings apply). F14 remains partial pending references/outline.
QA details from run 46239739273 on the v0.28 APK: F15 snippets passed after the 27b fix, with no NUL-insertion or app-crash log entries. F03/F09 passed; R08 default shortcuts passed, while QA judged both initially failing R08 assertions to be harness issues (custom terminal canvas is absent from UIAutomator; keybindings title is clipped). R08 custom user-binding proof and removing a default remain pending v4.8. F14 remains partial pending references/outline despite passing hover, definition, rename and format checks. F20 settings.json restore failed. R09/R10 were not directly tested in v4.7 and remain unverified.
