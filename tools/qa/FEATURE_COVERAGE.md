# KeyPort feature inventory and QA coverage (from the 98 palette commands, manifest, Settings.kt, key handling at d5eb0ed)
Legend: PASS-run = a script row asserts it and it has passed on an emulator run; ROW = row written, not yet run; MANUAL = screenshot judgement only; NONE = no test. "touch" = finger input, "kbd" = hardware keys via adb. Nothing here is Verified until QA runs it alone and with earlier steps on a device.

| Area | Features | kbd | touch | Script / rows | Status |
| --- | --- | --- | --- | --- | --- |
| Launch | clean start, welcome panel, session restore, hot exit | y | - | run_f01_f22 F01, F20; qa_touch HF0 | PASS-run (F01,F20), ROW (HF0) |
| Editing | type, Backspace, Enter, select all, undo/redo | y | tap caret | e2e E1-E7, qa_features EF06-EF08, qa_touch GT1, HF1 | PASS-run (E-rows pending), ROW |
| Editing | duplicate, delete, move line, indent, comment, select next/line | y | - | run_f01_f22 F10 (move), R07; qa_features EF01-EF03, EF06 | partial; comment NONE (needs file content read) |
| Multi-cursor | add cursor above/below, Ctrl+D, Esc | y | - | R07 | PASS-run |
| Find / replace | Ctrl+F, Ctrl+H, replace all, flags | y | - | e2e E2; qa_features EF05 | ROW |
| Go to line / bracket / outline / block range | Ctrl+G, Ctrl+Shift+\, Alt+O | y | - | qa_features EF04; jump-bracket, outline, block range NONE | partial |
| Tabs | new, close, switch, overflow, restore | y | tap switch | F01, TABS, qa_touch GT3, qa_features EF19-EF20 | PASS-run (kbd), MANUAL (touch) |
| Files | open file (SAF), save, save as, open folder, tree, recent files/folders, Quick Open | y | tree tap | F10, F03, TREE, E1; EF12, EF15 | PASS-run; Save As, Recent folders NONE |
| VIEW intent | open with KeyPort, cold/warm, session race, unreadable uri | - | - | r15a_rows, qa_touch TV0-TV4 | FAIL/unknown (see R15a), ROW |
| Large files | 2 MB light mode, 12 MB read-only viewer, goto in viewer | y | - | R01, R01b | PASS-run |
| Encoding / line endings | CRLF keep, windows-1252, reopen with encoding, LF/CRLF commands | y | - | F19; commands NONE | partial |
| Settings | settings.json, keybindings.json, theme, font size, tab size, insertSpaces, wordWrap, autosave | y | - | F17, F20, R08; qa_features EF16-EF18; fontSize/tabSize effects NONE | partial |
| Themes | cycle (Ctrl+Alt+T), lazy themes | y | - | F17, R16a | PASS-run (cycle) |
| Fold | fold/unfold, all, wrap interaction, panes | y | gutter tap | fold_rows FOLD0-14 | PASS-run (30e); needs rerun on later builds |
| Split view | split, focus panes, shared doc | y | tap pane | R06; landscape L4 | PASS-run (kbd) |
| View | zoom, word wrap, sidebar, markdown preview | y | - | F15; qa_features EF09-EF11 | partial |
| Snippets / tab stops | prefix expansion, placeholder order, Shift+Tab prev(), nested stop, $0 body stop, $1 mirrors, a language with no snippets, user snippets.json (unscoped and python-scoped) | y | - | F15; snippet_rows.sh SNP-EXPAND, SNP-STOPS, SNP-BACK, SNP-NESTED, SNP-FINAL, SNP-MIRROR, SNP-PLAIN, SNP-USER-GLOBAL, SNP-USER-TXT-BUILTIN, SNP-USER-SCOPE, SNP-USER-SCOPED | ROW (gate matrix, needs hw.keyboard=no; the four SNP-USER rows need kp-user-snippets 29aeb0c) |
| Terminal | local prompt, focus, new/close/switch, ssh, paste, copy mode, search scrollback, scroll | y | tap, drag | F06, R05, R08; qa_touch TT*, GT5-GT8 | local shell is not bash (product); touch scroll absent (product) |
| SSH/SFTP | connect, browse, quick open, grep, remote edit/save, remote tree, replace | y | - | F11, F12, R03, R04, R09 remote | partial; needs the QA server, not the user's VPS |
| Git (remote) | status, diff, log, blame, stage, commit, pull, push, stash, branch | y | - | F13 (status only) | mostly NONE |
| Python | completion, diagnostics, hover, definition, references, rename, format, outline, run (F5), pdb debug | y | - | F11 diag, F14 (def, rename, format), hover; F5/pdb need server | partial |
| Tasks | tasks.json, run task, rerun, error jump (F8) | y | - | NONE | NONE |
| Palette | open, filter, run command, scroll, selection | y | tap row | landscape L3, qa_features EF13 | PASS-run (L3 harness fixed in v3) |
| Soft keyboard | opens on tap, layout above keyboard, landscape | - | y | qa_touch GT4, TT5; landscape L6 | ROW, needs hw.keyboard=no |
| Rotation / small screens | landscape, 480dp, split-screen, fold chip | y | - | landscape v3, R15a 320-327, qa_touch HF2-HF3 | partial |
| Performance | cold start, 5000-file tree, theme loop, soak | - | - | r16_rows | not run |
| Crash/leak | logcat crash gate on every row | - | - | all scripts | PASS-run |

Not testable on the emulator: real Gboard composing/commit, multi-touch, text-selection handles, hardware back gesture, other file managers' chooser UI. Those need the user's phone.
New in this pass: qa_features.sh (EF01-EF20, keyboard sweep), qa_touch.sh (TV, TT, GT, HF), exit-1-on-FAIL in every script, MANUAL for non-assertions.
