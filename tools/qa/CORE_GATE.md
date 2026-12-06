# KeyPort core gate: 20 items (proposal from the fix owner, for QA to adopt as the single gate)

Rule: every item runs on ONE exact kp-merge build, in landscape and portrait on the Infinix geometry (2400x1080 and 1080x2400 at 420 dpi), keyboard-first input through the real IME path (InputConnection) where the harness can, hardware keys where it cannot. Each item is a row that fails on the bug he reported. "Status" = what exists today (script) / what is missing.

TYPE AND EDIT (soft keyboard)
1. Type letters, digits, space, Enter in a code file; saved file equals typed text (completion_ime_rows). Exists.
2. Backspace/delete: single char, line start joins lines, selection delete; no NUL, no lost char (completion_ime_rows + BracketImeTest). Partly; add line-join row.
3. Hardware/IME letter over a one-char selection replaces it, never a NUL (BRACKET-ONECHAR). Exists.
4. Brackets: ( [ { auto-close, type-over, Backspace removes pair, Enter between {} gives 3 lines, none inside strings/comments (bracket_rows). Exists; soft-key path asserted in BracketImeTest, Gboard stays MANUAL.
5. Select Enclosing Brackets (Ctrl+Alt+]) grows 4 steps; plain ']' still types (ENCLOSE, PLAINCLOSE). Exists.
6. Completion popup: shows under the caret, accept inserts, flips above at the bottom, never covers the caret row, stays inside the screen (merged_flip_rows + completion_ime_rows together). Exists. The session-life half (popup still opens after a Settings visit, and only when there is something to complete) is measured by r02_popup_rows.sh.
7. Arabic typing and RTL line (Gboard Arabic). MANUAL by design (runner has no Arabic keyboard); unit test through the InputConnection stays.

SELECT, SCROLL
8. Select: long-press word, drag handles, Select All, copy/paste via bar and palette (bar_clipboard_rows). Exists.
9. Fast fling and thumb-drag scroll: no rebound to the caret line (GAP-FLING, GAP-FLING-TWICE, MIDGLIDE; fix 8b85566). Rows exist; MIDGLIDE v11 still has to go red on main.
10. Tap after a fling lands on the visible line (Ln >= 40 in MIDGLIDE). Exists in v11.
11. Scroll to end of a large file with the keyboard up: caret stays visible, no jump (fold_rows block, large file). Check coverage.

TABS, FILES, LAYOUT
12. Welcome closes to an EMPTY editor, no untitled tab (WELCOME-CLOSE). Exists.
13. Tabs: new, switch, close, close the last one; each tab keeps its own text and caret (ux/stack_restore rows). Exists.
14. Open a file from the folder picker, edit, save; saved bytes equal (every script's fixture). Exists.
15. Split: both panes show their file; a non-text tab leaves no empty pane; portrait split (SPLIT-NONTEXT). Exists.
16. Settings opens full screen, landscape and portrait, with an on-screen exit (SETTINGS-FULLSCREEN). Exists.
17. Theme change reaches sidebar, tabs, status bar, find bar, palette, settings, link screen in all four themes (THEME-APPWIDE + frames of gate_walk). Rows exist; the frame review is the manual part.
18. Keyboard-first: every shortcut also in a menu or the palette; every overlay has an on-screen exit; no layout shift when the IME shows/hides (ux_audit, layout_check). Exists.

TERMINAL
19. Terminal: keyboard shows and hides by tap/Back with NO extra newline or prompt tick (GAP-PTY-IME). Row exists but is NO-SIGNAL; needs the tap/Back/tap/Back path with prompt ticks compared. MISSING signal.
20. Terminal typing, Backspace, Enter, Ctrl chords (term_chords_rows, pty_rows) and Python/ash command runs. Exists.

CROSS-CUTTING
- Fresh install first launch (gate_walk), no ANR, no crash in logcat across the whole run (any FATAL or ANR in com.keyport = FAIL).
- Fixture opens via the folder picker with the 12 s wait + ANR "Wait" answer (6af3c20).

What he finds on the phone and the gate does not yet catch: (a) real Gboard behaviour (composition, autocorrect, dead-key swipes): only BracketImeTest and the manual row; (b) 32-bit ARMv7 specifics (build runs on x86_64 emulator); (c) PTY IME newline (item 19). These three are the honest gaps.
