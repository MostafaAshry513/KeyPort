Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 30722b045a2d6c11c61366d44d4b9b06f7d7f0d1, run 50322173433

| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
| TV0 | implicit VIEW text/plain content:// resolves to KeyPort (1) | PASS | cmd package query-activities |
| TV1 | cold implicit VIEW opens ta.txt as the ACTIVE tab (editor shows its content=1) | PASS | tv1.xml TV1.png |
| TV5 | VIEW content:// text: tab named ta.txt (nodes 1) and the Ctrl+E recent-files palette lists it by name (palette open=1 after 1s, name nodes 1, numeric id nodes 0, expect 0) | PASS | tv5.xml TV5-recents.png |
| TV2 | VIEW tb.txt with a restored session: tab present (1) and ACTIVE (selected=1) | PASS | tv2.xml TV2.png |
| TV3 | VIEW sent right after launch: ta.txt tab present (1) and ACTIVE (selected=1) | PASS | tv3.xml TV3.png |
| TV4 | VIEW of an unreadable uri: the app says so on screen ("Cannot open file" nodes 1, appeared after 1s) and stays alive; judge TV4.png | MANUAL | TV4.png tv4.xml |
| TV1d | VIEW from the Files app (real read grant): tab tadl.txt present (1), no 'Cannot open file' dialog (0, expect 0) | PASS | tv1d.xml TV1d.png tv1d-files.png keyport-logcat.txt |
| TV5d | Files-app VIEW: the Ctrl+E recent-files palette lists tadl.txt by name (palette open=1 after 1s, nodes 1) not a numeric id (nodes 0, expect 0) | PASS | tv5d.xml TV5d-recents.png |
| TV3d | Files-app VIEW right after launch: tab tadl.txt present (1) | PASS | tv3d.xml TV3d.png |
| WEL1 | fresh install: the first tab is the Welcome tab (tab text x1) and the full shortcut text 'Open file by name' is visible (1) | PASS | wel1.xml WEL1.png |
| CLOSE1 | Ctrl+W on a clean tab closes it and returns to Welcome when it was the last (untitled before: 1, expect >=1; after: Welcome x1, untitled x0, expect 0) | PASS | cl1a.xml cl1b.xml |
| TABX1 | tapping the tab close button of a second tab closes it (after: Welcome x1, untitled x0, expect 0) | PASS | tx1.xml tx1b.xml TABX1.png |
| GUEST0 | exactly one launcher activity in the manifest (found 1, expect 1) | PASS | launchers.txt |
| GUEST1 | Remote menu has 'Join as Guest' (1) and tapping it opens the guest pairing screen (1); the bar was swiped along its own y=74 to reach Remote | PASS | gst2.xml gst4.xml GUEST1.png |
| TA1 | first terminal open on a fresh install keeps the UI responsive (terminal header drawn: 1, File menu answered: 1 (-1 = menu bar not reachable with the terminal open), 1797606751-1797606741 s elapsed incl. dumps) | PASS | ta1h.xml ta1m.xml TA1-open.png |
| TA2 | within ~20 s of the first open the shell runs a command (file written: 1) | PASS | ta1.txt (the file the shell wrote, copied off the device on the attempt that decided this row) |
| TERMRESIZE1 | keyboard shown/hidden 3 times sends the shell few window-size signals, counted only once the trap armed (SIGWINCH lines: 0, expect <= 6; ARMED 1) | PASS | winch.txt (the trap's own file, copied off the device) TERMRESIZE1.png |
| TERMRESIZE1-CTL | the TERMRESIZE1 verdict refuses a zero when the trap never armed, passes a zero when it did, and reds a storm | PASS | armed and no resize -> 1; armed and 3 -> 1; armed and 6 (the bound) -> 1; armed and 7 -> 0; never armed and no resize -> 2; a count with no proof of arming -> 2; an empty ARMED reading -> 2; an empty count reading -> 2 |
| TT0 | terminal header found (xy=427 341) | PASS | th.xml |
| TT1 | with the terminal fullscreen a tap on its surface keeps focus on it (header node 1, expect 1; blue border samples before 40 after 40 of 40, expect >=4 both) | PASS | TT1.png tt1.xml tt1pre.raw tt1.raw |
| TT1b | after closing the terminal, tapping the editor moves focus to it (terminal header nodes 0, expect 0) | PASS | TT1b-editor-tap.png tt1b.xml |
| TT2 | tap in the terminal moves focus from the editor to it (blue pixels on the terminal pane left border below its header with the editor focused 0 of 40, expect <=3; after the tap 40, expect >=8; header node 1, expect 1) | PASS | TT2.png tt2.xml tt2pre.raw tt2.raw |
| TT3 | after tapping the terminal the IME is attached to the terminal view, not the editor (  mServedView=app.keyport.ide.TerminalPane{b1a9be9 VFED..... .F...... 0,0-959,1126 aid=1073741828}) | PASS | TT3-ime.txt |
| TT4 | with the terminal hidden, tapping the editor attaches the IME to the editor (  mServedView=app.keyport.ide.KpEditor{67ab0a8 VFED..... .F...... 0,0-959,1135 aid=1073741829}; attached on read 1 of 8) | PASS | ime-ed.txt |
| TT5 | soft keyboard appears on tapping the editor (needs hw.keyboard=no; mInputShown=true count 1) | PASS | ime-ed.txt |
| TT6 | new terminal then Ctrl+PgUp keeps focus on the terminal (header node 1, expect 1; blue border 40 of 40, expect >=4) | PASS | tt6.xml tt6.raw |
| GT1 | tap on the first text line puts the caret on line 1 (status 'Ln 1, Col 6') | PASS | g1.xml |
| GT2 | finger drag scrolls the editor (canvas: the whole-screen hash is the reading) | PASS | screen 0dd760632043 -> 6b61f1701976 across the drag, editor still on screen (CodeEditor nodes 1 in gt2b.xml); GT2-scrolled.png |
| GT3 | tapping the first tab switches to it (judge GT3.png: first tab selected) | MANUAL | GT3.png |
| GT4 | tapping the editor opens the soft keyboard (mInputShown count 1) | PASS | gt4-im.txt (dumpsys input_method as this row read it) GT4-keyboard.png |
| GT5c | Ctrl+backtick opens the terminal focused (header node before 0 expect 0, after 1 expect 1; blue border 40 of 40, expect >=4) | PASS | GT5c-ctrl-backtick.png gt5c1.xml gt5c1.raw |
| GT5d | terminal opened with no project folder shows no all-files banner (nodes 0, expect 0; the banner appears only with a shared-storage folder open and no access, GAP-FS-DENIED covers that case) | PASS | gt5c1.xml |
| GT5 | local terminal runs a real shell: echo $((20+22)) > file gives '42' (expect 42) | PASS | kp2.txt (the file the shell wrote, copied off the device) |
| GT6 | finger drag scrolls terminal history (canvas: the whole-screen hash is the reading) | PASS | screen f4f880102ddd -> 77984f37681d across the drag, terminal still on screen (TerminalPane nodes 1 in gt6b.xml); GT6-term-scrolled.png |
| GT7 | tapping the terminal focuses it (header node 1, expect 1; blue border 40 of 40, expect >=4) | PASS | g7.xml g7.raw |
| GT8 | terminal font and size readable (judge GT8-font.png: monospace, same scale as editor, no clipped glyphs) | MANUAL | GT8-font.png |
| HF0 | first launch shows the welcome shortcuts (Ctrl+P text present) | PASS | hf0.xml HF0-first-launch.png |
| HF1 | typing on first launch reaches the editor (status 'Ln 1, Col 6') | PASS | hf1.xml |
| HF2 | rotate to landscape keeps text and the status bar ('Ln 1, Col 6') | PASS | hf2.xml HF2-landscape.png |
| HF3 | rotate back keeps text ('Ln 1, Col 6') | PASS | hf3.xml |
| HF4 | 'ls' lists a directory in the terminal: ls /system > file has bytes '98' and the line 'bin' (1); the shared Download dir is not used because an app without storage permission sees none of its files | PASS | ls.txt (the listing the shell wrote, copied off the device) |
| HF5 | 'clear' empties the terminal, no 'Unknown command' (judge HF5-clear.png) | MANUAL | HF5-clear.png |
| HF6 | Ctrl+P opens the palette after the terminal was used (input row present) | PASS | HF6-palette.png (weak, judge image) |
| MB1 | top menu bar shows all menu groups across its scroll (found 11/11 groups across 2 dump(s); 1 swipes along the bar's own y=74, union of 2 dumps) | PASS | mb1.xml, union in mb1u.xml |
| MB2 | File menu opens with shortcut labels (Save node 1, Ctrl+S label 1) and New File adds a tab (untitled tabs 0 -> 1) | PASS | mb2b.xml mb2d.xml MB2-file-menu.png |
| MB3-OPEN | Terminal menu > New Terminal opens the panel ('Terminal 1/1') and the header + adds one ('Terminal 2/2', + tapped 1); bar swiped along y=74 and the Terminal menu opened=1 | PASS | mb3e.xml |
| MB3-CLOSE | header x closes terminals down to a hidden panel (after 1st x 'Terminal 1/1', after 2nd x 'none'; x taps 1/1, expect 1/1) | PASS | MB3-closed.png |
| NAV1 | F6 moves focus out of the terminal (blue border 40 -> 0, expect >=4 then <=3) and cycles back to it within 3 presses (40/0; header node 1, expect 1) | PASS | nav1a.xml nav1a.raw nav1b.raw nav1c.raw |
| NAV2 | NO-CONTROL guard: the View menu lists part navigation with its shortcut (Focus Next Part, F6), found by bounded scrolling | PASS | found in nav2b.xml nav2s1.xml after 1 swipes at 1080x2400; no red control on any build we hold, so this is a guard and not proof of anything |
| NAV3 | Remote dropdown stays inside the screen (max node right edge 1080 <= screen width 1080) | PASS | nav3b.xml |
| SET1 | Settings menu opens the GUI settings screen (Font size / Theme / Word wrap rows) | PASS | set1c.xml |
| SET2 | tapping a theme in the picker applies it (quietlight visible after closing settings) | PASS | set1e.xml |
| SET3 | the theme change persists to settings.json on disk (quietlight matches 1) | PASS | set-json-after-close.txt (read after the picker closed) set-json.txt (the same file read with the picker open, for comparison) |
| LINK0 | pairing asks which mode joining devices get: Terminal or Project (same screen as host) | PASS | LINKUI-access.png |
| LINK0b | the room opens with its 6-digit code on screen | PASS | LINKUI-room.png |
| LINK0c | the terminal phone app shows its pairing screen (code field + Link button) | PASS | LINKUI-client.png |
| LINK8 | client pairing offers 3 connection types, remote marked as coming with the server | PASS | LINKUI-client.png |
| LINK9 | USB mode waits for the cable and explains USB tethering | PASS | LINKUI-usb.png |
| LINK1 | pairing self-test: wrong code rejected, right code links, host streams a screen frame (loopback) | PASS | keyport-logcat.txt: link-selftest ok x1, link-selftest FAILED x0, link-selftest x4 |
| LINK2 | linked device drives the host's own terminal session in the host's project directory (echo marker + pwd) | PASS | keyport-logcat.txt: link-share ok x1, link-share FAILED x0, link-selftest x4 |
| LINK3 | room takes a second device; terminal-only refused project files, promoted to full it reads them (access enforced on host) | PASS | keyport-logcat.txt: link-multi ok x1, link-multi FAILED x0, link-selftest x4 |
| LINK4 | access changes apply to live sessions: promoted device reads files, demoted device refused again | PASS | keyport-logcat.txt: link-multi ok x1, link-multi FAILED x0, link-selftest x4 |
| LINK5 | transport is protected: a wrong HMAC proof after pairing is rejected (no plain-TCP session) | PASS | keyport-logcat.txt: link-crypto ok x1, link-crypto FAILED x0, link-selftest x4 |
| LINK6 | kick revokes: the room code rotates and the kicked device cannot rejoin on the old code | PASS | keyport-logcat.txt: link-revoke ok x1, link-revoke FAILED x0, link-selftest x4 |
| LINK10 | Project mode: a promoted guest is told its level, receives a JPEG of the host window, its touch and key frames are accepted, demotion re-routes it to the terminal screen | PASS | keyport-logcat.txt: link-mirror ok x1, link-mirror FAILED x0, link-selftest x4 |
| LINK7 | pairing is attempt-limited: five wrong codes lock new joins for a minute even with the right code | PASS | keyport-logcat.txt: link-lockout ok x1, link-lockout FAILED x0, link-selftest x4 |
| QP1 | Ctrl+P with a folder open shows matching project files for a typed query | PASS | QP-folder-query.png |
| DIRTY1 | hot-exit restore: keybindings.json reopened after a restart with no edits shows no unsaved dot (tab before 1 / after 1, dots after restart 0, expect 0; dots before 0) | PASS | DIRTY1-opened.png DIRTY1-restored.png dy2.xml |
| AB1 | Ctrl+B opens the sidebar with the activity bar (Files, Search, Git, Run, Devices, Settings) | PASS | AB-bar.png |
| AB2 | Devices panel shows the room controls (Pair devices row) | PASS | AB-devices.png |
| AB3 | Run panel lists run actions (Run current file F5) | PASS | AB-run.png, AB-git.png |
| AB4 | Ctrl+B again hides the sidebar panel (Run panel's own row before 1, expect 1+; after 0, expect 0; the icon rail always stays) | PASS | ab3.xml ab4.xml |
| AB5 | Ctrl+Shift+E opens the Explorer panel (or the folder picker when no project is set) | PASS | ab5.xml |
| SB1 | the sidebar has no separate Hide button (Hide text count 0, expect 0) and still shows the section entries | PASS | SB-open.png sb1.xml |
| SB2 | tapping the box of the section that is open (Files) closes the sidebar (Explorer panel hint nodes before 1, expect 1+; after 0, expect 0) | PASS | SB-closed.png sb1.xml sb2.xml |
| WELROW1 | tapping the Welcome row 'Command palette' opens the command palette (typed query lists a command) | PASS | WELROW1.png |

Tested build: run 49926223227 (product ae2c2203e918202b3bec9e413c9ec1cb58697238)
