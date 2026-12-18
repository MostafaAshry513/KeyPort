| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 30722b045a2d6c11c61366d44d4b9b06f7d7f0d1, run 50322173433

adb uid: uid=0(root) gid=0(root) groups=0(root),1004(input),1007(log),1011(adb),1015(sdcard_rw),1028(sdcard_r),1078(ext_data_rw),1079(ext_obb_rw),3001(net_bt_admin),3002(net_bt),3003(inet),3006(net_bw_stats),3009(readproc),3011(uhid),3012(readtracefs) context=u:r:su:s0
| R15-FIXTURE | the project folder is granted and lt.py is listed in the tree (SAF open retried up to 3 times) | PASS | tree dump g1.xml: the last open attempt, the one this verdict came from. An attempt that was not needed wrote nothing, so the cell names the file that exists |

geometry tablet: Physical size: 1080x2400Override size: 1600x2560 | Physical density: 420Override density: 240
layout line tablet-tree: layout w=1067 h=1623 land=0 short=0 squeeze=0 side=dock panel=298 split=none term=0 chrome=2 rail=46
layout line tablet-split: layout w=1067 h=1623 land=0 short=0 squeeze=0 side=dock panel=298 split=side term=0 chrome=2 rail=46
layout line tablet-split-off: layout w=1067 h=1623 land=0 short=0 squeeze=0 side=dock panel=298 split=none term=0 chrome=2 rail=46
tablet status nodes: editor 1 / tree 1 / split 1
| R15-LAYOUT-LINE | the app writes the layout line at all (9 lines in the capture); every row below reads it and treats a missing line as FAIL | PASS | logcat KeyPort:W |
| R15TAB-DOCK | tablet 1067dp: the sidebar docks beside the editor (layout line side=dock) with the panel inside the app's own 160..360dp clamp; a missing line is a FAIL | PASS | layout line after 1s: layout w=1067 h=1623 land=0 short=0 squeeze=0 side=dock panel=298 split=none term=0 chrome=2 rail=46; 401-tablet-tree.png |
| R15TAB-SPLIT | tablet 1067dp: Ctrl+backslash splits side by side (layout line split=side, then split=none when pressed again) and the focused pane keeps its status bar (nodes 1); a missing line is a FAIL | PASS | on: layout w=1067 h=1623 land=0 short=0 squeeze=0 side=dock panel=298 split=side term=0 chrome=2 rail=46 / off: layout w=1067 h=1623 land=0 short=0 squeeze=0 side=dock panel=298 split=none term=0 chrome=2 rail=46; 403-tablet-split.png |
| R15TAB-ALIVE | tablet: app alive and the editor status bar is drawn (editor 1, tree 1, split 1) | PASS | 400-tablet-editor.png, 401-tablet-tree.png, 402-tablet-palette.png, 403-tablet-split.png, 404-tablet-settings.png |
| R15TAB-LAYOUT | tablet width: the editor keeps most of the width beside a docked panel, menu bar and tab strip unclipped, palette and settings readable | MANUAL | 400-tablet-editor.png, 401-tablet-tree.png, 402-tablet-palette.png, 403-tablet-split.png, 404-tablet-settings.png (REQUIRED) |

geometry split-like: Physical size: 1080x2400Override size: 1080x1100 | Physical density: 420
layout line short-editor: layout w=411 h=371 land=1 short=1 squeeze=0 side=float panel=160 split=none term=0 chrome=2 rail=46
layout line short-tree: layout w=411 h=371 land=1 short=1 squeeze=0 side=float panel=160 split=none term=0 chrome=2 rail=46
layout line short-before-split: layout w=411 h=371 land=1 short=1 squeeze=0 side=closed panel=160 split=none term=0 chrome=2 rail=46
layout line short-split: layout w=411 h=371 land=1 short=1 squeeze=0 side=closed panel=160 split=stack term=0 chrome=2 rail=46
layout line short-split-tree: layout w=411 h=371 land=1 short=1 squeeze=0 side=float panel=160 split=stack term=0 chrome=2 rail=46
layout line short-split-off: layout w=411 h=371 land=1 short=1 squeeze=0 side=float panel=160 split=none term=0 chrome=2 rail=46
| R15SHORT-LINE | split-screen 411x371dp (the layout line is authoritative): the layout line reports the short window (short=1) and two chrome rows (chrome=2), so the visible groups are whole and the row marks that more exist (the full line is printed in the evidence column); a missing line is a FAIL | PASS | layout line: layout w=411 h=371 land=1 short=1 squeeze=0 side=float panel=160 split=none term=0 chrome=2 rail=46; 410-short-editor.png |
| R15SHORT-SPLIT | split-screen 411x371dp (the layout line is authoritative): Ctrl+backslash stacks the panes (layout line split=stack, the window is under 600dp, then split=none when pressed again) and the focused pane keeps its status bar (nodes 1); a missing line is a FAIL | PASS | on: layout w=411 h=371 land=1 short=1 squeeze=0 side=closed panel=160 split=stack term=0 chrome=2 rail=46 / off: layout w=411 h=371 land=1 short=1 squeeze=0 side=float panel=160 split=none term=0 chrome=2 rail=46; 413-short-split.png, 414-short-split-tree.png (the same stacked split with the floating tree open) |
| R15SHORT-ALIVE | split-screen: app alive, editor status bar drawn (editor 1, tree 1, split 1) | PASS | 410-short-editor.png, 411-short-tree.png, 412-short-palette.png, 413-short-split.png |
| R15SHORT-LAYOUT | short window: menu bar and tab strip readable without eating the editor, palette and the floating tree usable, nothing clipped off the bottom. chrome= in the layout line describes the NON-squeezed layout: with the IME up the tab strip is skipped and the menu row carries the document name inline, so the one visible chrome row in 413-short-split.png is not a lost row | MANUAL | 410-short-editor.png, 411-short-tree.png, 412-short-palette.png, 413-short-split.png (REQUIRED) |

geometry landscape-914x411: Physical size: 1080x2400Override size: 2400x1080 | Physical density: 420
layout line landscape: layout w=914 h=363 land=1 short=1 squeeze=0 side=closed panel=255 split=none term=0 chrome=1 rail=46
menu row landscape (sidebar closed): menu-row w=1350 content=1329 max=0 overflow=0 groups=11
| R15MENU-LAND-ROW | landscape 914x411dp with the sidebar closed: one chrome row (chrome=1), all eleven groups fit so the row does not scroll (menu-row overflow=0), and the row wrapped its content: content 1329 (the groups' real width) against w 1350, a gap of 21 px inside 0..40; code that fills the cap reads w about 125dp larger. A missing line is a FAIL | PASS | layout: layout w=914 h=363 land=1 short=1 squeeze=0 side=closed panel=255 split=none term=0 chrome=1 rail=46 / menu: menu-row w=1350 content=1329 max=0 overflow=0 groups=11; 430-land-row.png |
| R15MENU-LAND-VIS | landscape 914x411dp with the sidebar closed: the tab strip starts straight after the last group (Remote) with no empty band, menu groups whole. With the tree docked at this width the row overflows by design and the right-edge chevron is the correct mark, which is what 401-tablet-tree and the portrait rows cover | MANUAL | 430-land-row.png (REQUIRED) |

geometry reset: Physical size: 1080x2400 | Physical density: 420
layout line reset: layout w=411 h=866 land=0 short=0 squeeze=0 side=closed panel=160 split=none term=0 chrome=2 rail=46
| R15TAB-RESTORE | after wm size/density reset the app still draws the editor (status nodes 1) and is alive | PASS | 420-reset.png |
menu row portrait: menu-row w=937 content=1329 max=413 overflow=1 groups=11
menu row open: menu-row-open group=Remote off=392 w=937 max=413
| R15MENU-411-OVERFLOW | 411dp portrait: the menu row reports overflow=1 (eleven groups, about 365dp of row) and Alt+F then ten Right presses brings the last group on screen (menu-row-open group=Remote, off=392); a missing line is a FAIL | PASS | menu: menu-row w=937 content=1329 max=413 overflow=1 groups=11 / open: menu-row-open group=Remote off=392 w=937 max=413; 440-portrait-menu.png, 441-portrait-remote.png |
| R15MENU-411-VIS | 411dp portrait: the right-edge chevron is visible with no menu open - the chevron is the signal, the fade behind it is only a soft hint and is close to invisible on the bar colour - and Remote is fully on screen after the cycling | MANUAL | 440-portrait-menu.png, 441-portrait-remote.png (REQUIRED) |

Tested build: run 49926223227 (product ae2c2203e918202b3bec9e413c9ec1cb58697238)
