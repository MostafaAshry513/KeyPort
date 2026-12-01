# KeyPort progress

Updated: 2026-12-01

**Verified (the real bar): [##########----------] 48%**

Built but not yet verified by QA: [######--------------] 28%

Verified steps: F01, F03, F04, F05, F09, F10, F11, F15, F16, F18, F19, F21, R01b, R02, R05, R06, R07, R08, R09

Built, waiting for QA: F02, F06, F07, F08, F12, F13, F14, F17, F20, F22, R01a, R03, R04, R10

Not started: R11, R12, R13, R14, R15, R16, R17

## 2026-12-01 QA fixes (kp-qa-fixes)

A tab that starts as the Welcome screen takes the name untitled.txt on the first keystroke, so Save As suggests untitled.txt and a hot-exit restore brings the text back as a normal file instead of a second Welcome tab. The close button on every tab is now a 40dp tap target instead of about 32x20dp.

The QA gate has a new job (abi) that fails when the APK has no lib/armeabi-v7a, when libtermux.so or libbusybox.so is missing from that slice, or when any 32-bit native lib is not ELF32 ARM, so a 32-bit phone cannot be handed an APK whose terminal JNI is missing.

## Latest fully green QA gate (2026-12-01)

Gate run 46606565088 (build 46606255687 on kp-welcome-close 9af8fa4, QA f8df3fd): no FAIL rows in features, pty, touch, fold or landscape.

That gate covers the Welcome tab on a fresh start (WEL1), File > Close File with Ctrl+W (CLOSE1), the close button on every tab (TABX1) and the Welcome screen that wraps its text on narrow screens.

Builds now ship arm64-v8a, armeabi-v7a and x86_64 (32-bit phones install). Embedded Python is 3.11 because Chaquopy 3.12 has no 32-bit runtime. Gate run 46607378898 (build 46607042347 on kp-armv7 a47106b) had no FAIL rows in features (completion, LSP, terminal), pty, fold or landscape; its only FAIL rows were the Welcome rows, which that branch did not contain yet.

Merged to main (gate run 46631191986 on build 46630209131, QA 373195b): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-narrow: on phone widths (under 600dp) the open sidebar section floats over the editor, and Welcome rows stack the key above the description under 380dp. kp-qa2: Project-mode guest text commits Arabic, emoji and accented characters on the host instead of dropping them, the activity bar scrolls on short screens, the Welcome "Remote menu" row runs Join as Guest, and the wide key column is 128dp.

Merged to main (gate run 46623985628 on build 46615039096, QA 0fd63c4): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

Merged branches, in order: kp-dirty-restore (hot-exit restore no longer shows saved files as unsaved), kp-welcome-keys (Welcome shortcut keys wrap, narrow key column), kp-guest-entry (one launcher icon, guest client reached from Remote > Join as Guest), kp-term-resize (terminal resize storm fix), kp-qa-fixes (Welcome tab renames on first edit, 40dp tab close target, 32-bit library check in the gate), kp-welcome-sidebar (Welcome rows run their command, activity bar icons, tapping the open section closes the sidebar, Hide button removed), kp-guest-modes (guest Terminal mode and Project mode that mirrors the host window; Files browser and guest editor removed).

Previous green gate: run 46579915911 (terminal edge hardening).

Gate run 46579915911 (build 46579468565 on kp-term-edge b1edddb, QA 9a7b16b): no FAIL rows in layouts or features.

On top of the previous gate this one covers terminal edge hardening: when the first shell fails to start the fallback banner and prompt are always drawn (they could be lost while the temporary screen was gone), and input queued during shell preparation is dropped when another shell already took over so stale bytes cannot flush into a later shell.

Earlier green gate: run 46575585322 (build 46571588249 on kp-term-async 0ad2154, QA 3497e28): no FAIL rows in layouts or features.

That gate covers the terminal first-open work: the first terminal open no longer blocks the UI (TA1: header drawn, File menu answered) and the shell runs a command within 20 s of the first open (TA2). It also covers the USB link crash fix (LINK9 passes, no FATAL EXCEPTION in logcat) and the full Link self-test (LINK1-7: pairing, driving the host terminal, access enforced on live sessions, HMAC transport proof, kick revoke, attempt lockout).

Earlier green gate: run 46555715222 (build 46554736242 on kp-nav-menu 7b8de6f, QA 91cd1b4): no FAIL rows in features, pty, touch, fold or landscape.

Verified in that gate: touch and implicit VIEW open (TV*), terminal focus and keyboard (TT*, GT*, HF*, PTY*), editor features (EF*), folding incl. gutter taps (FOLD*), menu bar and dropdowns incl. on-screen shortcuts and screen-edge clamp (MB*, NAV1-3), settings screen (SET*), Link/room pairing UI and encrypted link self-test (LINK0-9), sidebar activity bar (AB*), quick open (QP1), landscape layouts (L*).

The step lists above (F*, R*) are from 2026-11-29 and are not recomputed here.

Merged to main (gate run 46650343683 on build 46645164484, QA kp-qa-work 3b2950a): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-sbclose: on phone widths (under 600dp) the floating sidebar closes as soon as a file is opened from the tree or the remote tree, and a tap outside the panel dismisses it, so the panel no longer covers the editor and its status line. The panel starts below the menu bar, so File/Edit/Selection and the tab strip stay reachable.

Merged to main (gate run 46650363180 on build 46647198901): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-relwf: adds the release-check workflow (static ABI packaging, fresh install, in-place upgrade over the previous APK, ARMv7 runtime rows) and a versionCode that rises with every CI build (42 plus the repository run number). CI now restores one stable keystore from the repository secrets and signs every build with it, instead of the runner's throwaway debug key, so a new APK installs over the previous one.

Merged to main (gate run 46651618275 on build 46651193041): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-sbfix: the floating sidebar is clamped between the menu bar and the status bar in every overlay-open state, so it no longer runs over the status line. Moving focus to the editor or the terminal closes it, so terminal columns and editor tabs are not clipped while it is up, and the tab strip is drawn whenever a terminal is open so the terminal gets its own row below it.

Merged to main (gate run 46655383061 on build 46653327941): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-guest2: a debug build can be pointed at a host and room code from the command line, so a second emulator can join as a guest without typing a pairing code, and tools/qa/qa_guest2.sh plus the qa-guest2.yml workflow drive the two-emulator check (guest keystrokes reach the host shell, the host screen mirrors back). The extras are read only when the app is debuggable, so a release build ignores them.

Merged to main (gate run 46666762507 on build 46665107634): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-chrome: on short screens with the terminal open the editor tab strip is not drawn, so the terminal keeps the column; the floating panel no longer pads for a status bar that is not drawn; the panel's scrim and body are no longer Tab/D-pad stops.

Merged to main (gate run 46682799895 on build 46680920499; matrix run 46682805144 with 0 FAIL on all six screens): no FAIL rows in touch (70 pass), pty (13), features (19), landscape (18) or fold (20).

kp-tabsclear: on phone widths the floating sidebar panel starts below the tab strip, so open tabs and their close buttons are not covered while the panel is open.

kp-dbgguard: the build workflow also builds and uploads a release APK (KeyPort-release-apk). Workflow-only change, the app code is the same as the previous gate. Release check run 46690982289 on build 46689010302: 0 FAIL, DBG1 (release APK has no debug flag), DBG2 (debug APK keeps it), versionCode 271 -> 274, same signing certificate, upgrade rows pass.

kp-relsign: the release APK is signed with the same stable CI key as the debug APK, so it installs and upgrades in place, and it carries no debug flag. Release check run 46698665801 on build 46697717212: 0 FAIL (R-REL1 installs over debug, R-REL2 not debuggable, R-REL3 starts, R-UPG1-3, SIG2 same cert).

kp-editmenu: Edit menu now has Undo, Redo, Cut, Copy, Paste, Select All, Copy Line Up (Shift+Alt+Up, which used to duplicate downward), Insert Line Below/Above (Ctrl+Enter, Ctrl+Shift+Enter), Join Lines, Sort Lines, Uppercase/Lowercase, Trim Trailing Whitespace. Gate run 46695270533 on build 46694629118: 0 FAIL, 140 PASS.

kp-editfix: Sort Lines leaves the final empty line alone, Transform case keeps the selection end when the length changes, EditOpsTest added. Gate run 46702865219 on build 46702193930: 143 PASS, 1 FAIL that was a harness assertion (EF08u judged undo by caret line; the dump shows the text aaa/bbb/ccc restored, so undo works). EF08c copy/paste, EF08x cut/paste and EF08e insert line below pass on the device.

kp-sortsel: Sort Lines on a selection that ends at column 0 of the next line sorts only the selected lines (it used to widen to the whole document). Gate run 46711171659 on build 46710334418: 146 PASS, 0 FAIL, including EF08u undo/redo, EF08c copy/paste, EF08x cut/paste, EF08e insert line, EF08s sort keeps the final newline, EF08t selection ending at column 0.
