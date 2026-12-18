| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 30722b045a2d6c11c61366d44d4b9b06f7d7f0d1, run 50322173433

geometry: Physical size: 1080x2400Override size: 2400x1080 | Physical density: 420
| W01 | fresh install opens on the Welcome tab with the editor visible, nothing overlapping, no dialog (REQUIRED frame W01-first-launch.png) | MANUAL | W01-first-launch.png |
| W01-NODES | Welcome content drawn (Open file by name nodes 1, expect 1+), Welcome tab has a close button (1, expect 1), status line 'Ln 1, Col 1' (1, expect 1+), no ANR or crash dialog nodes (0, expect 0) | PASS | w1.xml W01-first-launch.png |
| W02 | the Welcome panel lists the real shortcuts (open file by name, open folder, palette) and is fully readable (REQUIRED frame W02-welcome.png) | MANUAL | W02-welcome.png |
| W02-NODES | the Welcome shortcut list has its rows (6 of 6 key/label nodes present, expect 6) and no text node runs off the 2400x1080 window (0, expect 0) | PASS | w1.xml W02-welcome.png |
| W03 | Ctrl+N adds a second tab; the strip shows both names and a close button on each (REQUIRED frame W03-new-tab.png) | MANUAL | W03-new-tab.png |
| W03-NODES | after Ctrl+N the strip has two tabs: close buttons 2 (expect 2), the Welcome tab name still present (1, expect 1+) | PASS | w3.xml W03-new-tab.png |
| W04 | closing the second tab returns to the previous tab with the editor and status line intact (REQUIRED frame W04-tab-close.png) | MANUAL | W04-tab-close.png |
| W04-NODES | after Ctrl+W one tab is left: close buttons 1 (expect 1), status line present (1, expect 1+) | PASS | w4.xml W04-tab-close.png |
| W05 | gate.py opens from the tree, a keystroke reaches the editor and Ctrl+S saves it (status 'Ln 6, Col 12') (REQUIRED frame W05-file-edit.png) | MANUAL | W05-file-edit.png |
| W05-NODES | gate.py is open as a tab (close-button nodes 1, expect 1), the status line shows 'Ln 6, Col 12' (expect Ln/Col), and Ctrl+S wrote the typed x to the device copy (44 lines incl. the Arabic fixture line, expect 44; the typed x is the only 'x' and sits in a line that has no x in the fixture: lines with x = 1, expect 1) | PASS | e1.xml dev-gate5.py W05-file-edit.png |
| W06 | Ctrl+backslash splits into two panes that both draw the file, with a status line in the focused pane (REQUIRED frame W06-split.png) | MANUAL | W06-split.png |
| W06-NODES | split gives two panes that both draw the file (editor nodes with the file text 2, expect 2), a status line in the focused pane (1, expect 1+); Ctrl+backslash again merges them back (editor nodes 1, expect 1) | PASS | w6.xml w6b.xml W06-split.png |
| W07 | the Settings screen (palette: Open Settings) opens over the window and every section (Appearance, Editor, ...) is readable (REQUIRED frame W07-settings.png) | MANUAL | W07-settings.png |
| W07-NODES | the Settings screen is open (Close settings nodes 1, expect 1), the section titles Appearance (1) and Editor (1) are drawn (expect 1+ each), no text runs off the window (0, expect 0) | PASS | w7.xml W07-settings.png |
| W08 | a theme change repaints the editor AND the settings page, not just the editor (REQUIRED frame W08-theme.png) | MANUAL | W08-theme.png |
| W08-THEME-PIXELS | the theme change must alter pixels on screen (0.9411 of sampled pixels, expect > 0.02) AND the settings panel pixel (2200,300) must change colour (252629 -> 0d1017) | PASS | th-before.raw th-after.raw W08-theme.png |
| W08-SETTINGS-CLOSED | Esc closes the Settings screen (Close settings nodes 0, expect 0) | PASS | w8.xml |
| W10 | the terminal with the keyboard up: prompt and output readable, nothing clipped by the keyboard (borderline: with the keyboard up only about 4 prompt rows are left and the editor is hidden) (REQUIRED frame W10-terminal-ime.png) | MANUAL | W10-terminal-ime.png |
| W10-BANNER-IME | terminal open, project folder open with access missing, keyboard up (up, expect up): the terminal header is up (1, expect 1+) and the all-files banner is hidden so the pane keeps its rows (banner nodes 0, expect 0) | PASS | w10b.xml W10-terminal-ime.png |
| W10-PTY-NONEWLINE | positive control green (ctl x1, end x1 reached the PTY through cat); keyboard up/down/up/down = up/down/up/down (expect up/down/up/down); empty lines between ctl and end = 0 (expect 0, each is a newline the toggle sent to the shell) | PASS | pty-in.txt W10-terminal-ime.png |
| W11-TERMINAL-CLOSED | the terminal panel is closed and focus is in the editor before the find bar opens (terminal header nodes 0, expect 0); with the terminal focused Ctrl+F belongs to the shell | PASS | w11a.xml |
| W11 | the find bar takes 'gate_17', highlights the one match and the match count reads 1/1 (REQUIRED frame W11-find.png) | MANUAL | W11-find.png |
| W11-NODES | the find field holds the query (text nodes 'gate_17' 1, expect 1+) and the count reads 1/1 (nodes 1, expect 1; gate_17 occurs once in the fixture) | PASS | f1.xml W11-find.png |
| W12-EDITOR-FOCUS | focus is in the gate.py editor: status 'Ln 20, Col 2' present, terminal header nodes 0 (expect 0) | PASS | w12a.xml w12b.xml |
| W12 | the Arabic line from the fixture renders right to left, joined and unclipped near the end of the file (status 'Ln 45, Col 2') (REQUIRED frame W12-arabic.png) | MANUAL | W12-arabic.png |
| W12-ARABIC-SAVED | after an edit and Ctrl+S through the app the device copy of gate.py still holds the Arabic line with exactly the bytes d9 85 d8 b1 d8 ad d8 a8 d8 a7 as its own line (1 such lines, expect 1) and the editor tree shows the word (1 nodes, expect 1+) | PASS | dev-gate.py w12c.xml W12-arabic.png |
gate_walk: 26 rows, 15 PASS / 11 MANUAL / 0 FAIL, 11 frames

Tested build: run 49926223227 (product ae2c2203e918202b3bec9e413c9ec1cb58697238)
