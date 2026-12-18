| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 30722b045a2d6c11c61366d44d4b9b06f7d7f0d1, run 50322173433

| IM-OVERLAY | an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does | PASS | instrument.txt: OK (1 test); files /sdcard/Download/ovime_overlay.txt absent, ovime_control.txt present; anr.txt: anr: tag=ime-overlay hide_error_dialogs=1 (expect 1) dialog_at_setup=none dialog_pkg=unknown action=none dismissed=0 dialog_after=none  |

Tested build: run 49926223227 (product ae2c2203e918202b3bec9e413c9ec1cb58697238)
