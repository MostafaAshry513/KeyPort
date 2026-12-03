# KeyPort progress

Updated: 2026-12-02

**Verified (the real bar): [##########----------] 48%**

Built but not yet verified by QA: [######--------------] 28%

Verified steps: F01, F03, F04, F05, F09, F10, F11, F15, F16, F18, F19, F21, R01b, R02, R05, R06, R07, R08, R09

Built, waiting for QA: F02, F06, F07, F08, F12, F13, F14, F17, F20, F22, R01a, R03, R04, R10

Not started: R11, R12, R13, R14, R15, R16, R17

kp-rtl (R15 part 1): RtlScreenshotTest renders Arabic and mixed Arabic/Latin lines and checks edit commands and caret offsets on them; build.yml keeps the unit-test screenshots as an artifact (unit-screenshots). Build run 46757980671 green. Screenshot reviewed: Arabic letters join and shape correctly, mixed lines keep Latin runs left-to-right and Arabic runs right-to-left, numerals and quotes sit in the right place. Not yet checked on a device: caret movement and selection across direction changes with the arrow keys, and Arabic through the soft keyboard in the palette and find bars.

kp-fix1 + kp-fix2: QA findings 1-16 fixed (remote save snapshot, hot exit of remote tabs, tab order, per-tab LSP uri, symlink-safe atomic upload, literal replace, folder rename re-points tabs, scan generation, fold edge, indent style honored by Tab/Ctrl+]/format, snippet digit overflow). Build 46766163320 green. Gate 46759954744 on kp-fix1: only EF26 failed (Tab ignored Insert spaces off), fixed on kp-fix2.

kp-gutter: R11 gutter marks. Remote files show green (added), blue (changed) and red (deleted) marks at the left edge of the gutter, computed live against git HEAD by LineDiff (LCS with prefix/suffix trim). Git: Toggle Gutter Marks in the Git menu. LineDiffTest added (9 tests). Needs a real server for device proof. Build 46774731640 green.

kp-gutter2: QA review of the gutter fixed. Base text is CRLF-safe (GitBaseText), HEAD presence is checked with git cat-file exit status instead of sniffing output, a second schedule waits for the base load. GutterMarksTest renders the green, blue and red marks and checks pixels. Build 46775686060 green.

kp-rtl2: RtlScreenshotTest renders at the real window width (822px) with a long Arabic line and unwrapped bounds checks; wrap rows are proven by emulator rows RT1-RT3 (Sora computes wrap on background tasks). CI uploads unit-test-reports. Build 46776354583 green.

kp-lsp2: R12 built. Tabs of server files in TypeScript, JavaScript, Go and Kotlin use a language server run on the server over an SSH exec channel (stdio): hover, definition (opens other server files), references, rename, format, outline and diagnostics (squiggles and Problems). The project root is the nearest folder with tsconfig.json, package.json, go.mod, settings.gradle(.kts) or .git. A missing server shows its install command. RemoteLspTest covers command building, URIs and scope mapping. Not device-proven: needs a VPS with the servers installed. Build 46777448340 green.

kp-lsp3: remote LSP review fixes. Typing is synced to the server (debounced), so diagnostics follow the edits; a tab with no diagnostics clears the Problems list; closing a tab closes it on the right server (language plus project root, off the UI thread); a dropped server only forgets its own open files. Build 46778878729 green.
- kp-lsp4: remote LSP start failures cached 60 s (passive callers skip, explicit use retries, toast once). Build 46780354286 green.
- kp-rtl3: TextRow auto-truncate flips the visible window for RTL runs (long Arabic line was blank with wrap off). Build 46784996366 green; device row RT4-off pending.
- kp-remote1: RemoteFs create/mkdir refuse existing names; local Run/Debug copies go to a private per-user folder with per-tab names; download on its own channel; mtime stamp includes size; tree new/rename report real names and refuse collisions; deleted-folder tabs closed; SshTarget parser (IPv6, strict port). Build 46855541713 green.
- kp-remote2: case-only tree rename allowed; run folder setup via sh -c with 1-day prune. Build 46856355076 green.
- kp-set1: settings clamps 1-16 and darcula fallback, find/palette regex budget and code-point backspace, multi-cursor Tab keeps selections, windows-1252 undefined bytes via ISO-8859-1, large-file cut at a UTF-8 boundary, LSP signature offsets bounds-checked. Build 46858941248 green (S10Test flake cleared on rerun).
- kp-set2: link screen frames length-checked, guest resize on rotation, no leaked SSH session on reconnect, code-point typing/backspace in terminal and viewer, guest volume keys free, nested snippet strip, jedi code-point column + 500 KB source cap, viewer search generations, linked reads capped at 700 KB, status line hidden under the terminal, room host stopped on destroy. Build 46864934494 green.
- kp-set3: LSP rename refuses with a toast naming the other files when the WorkspaceEdit is cross-file, so no partial rename lands. Build 46865803592 green.
- kp-set4: F10/F11/Shift+F11/F6/Shift+F6 drive pdb while debugging, SSH connect opens a terminal first, link self-test restores the room, zoom/wrap/settings apply to both split panes. Build 46867508250 green.
- kp-set5: pdb keys route only while the terminal shows a (Pdb) prompt; debug state cleared on exit, quit, close and other runs. Build 46870331728 green.
- kp-set6: pdb session is dropped only after a (Pdb) prompt was seen and then lost. Build 46872199116 green.
- kp-icons: Material vector icons replace every emoji icon (rail, tree, tabs, buttons), tree focus only while Files panel shows, tree/terminal/tab semantics, 40x32dp icon buttons, tree Home/End/Page keys, Up/Down/Enter keyboard selection in Search/Git/Run/Devices panels. Build 46878929243 green.
- kp-land: landscape with the soft keyboard hides the tab strip and status line so the editor keeps about 78% of the visible column. Build 46879506111 green.
- kp-kbd: focus resets on touch, sidebar close leaves panel focus, panel selection clamped and scrolled into view, menu bar keyboard (F10 / Alt+F, arrows, Enter, Esc), squeezed landscape shows tab name, dirty dot and problems count in the menu bar row. Build 46881428901 green.
- kp-rail: the icon rail always shows (icons only when the sidebar is closed, same width), tap the active icon or Ctrl+B collapses, tapping a remembered panel focuses it; menu dropdown selection scrolls into view; F10 opens the menu unless a real (Pdb) prompt is showing, Alt+F always. Build 46883160037 green.
- kp-fix8: folds drop carets they hide and Ctrl+Alt+Up/Down skip folded lines, git gutter refresh per split pane, diagnostics squiggles in both panes, per-file remote LSP warm flag, RTL and multi-line extra selections drawn per character, rail icons and labels identical collapsed vs open
- kp-fix9: extra selections draw on the right wrapped row, skip off-screen lines and bound the draw cost; new command Terminal: Show SSH Public Key (works from the local shell)
- kp-shim: typing ssh [user@host] or key in the local ash shell now works (shell functions hand off through the window title); palette commands kept
- kp-shim2: ssh/key shims carry a per-session secret and a counter (forged output cannot start ssh, every call fires), flags refused, target validated
kp-gutter c67b0ad: git status bars moved to the gutter divider slot (no overlap with line numbers); fold arrows dim instead of vanishing with word wrap on; tapping a dimmed arrow explains folding is off while wrap is on. Build 46917344532 green; SP10 a/b/c PASS on device.
kp-rtmc d631988: extra-caret selection spans RTL glyphs and follows scroll; fold chips, fold arrows and git bars follow scroll (canvas arrives scroll-translated, overlays undo it once). Build 46930288928 green; FOLD-SCROLL, MC-SCROLL device PASS, GIT-SCROLL bar on line 60.
kp-ime 6c3bd9c: IME multi-caret routing (commit/composing/delete/key events at all carets, code-point-safe diffs, autocorrect baseline, composing mirror reset on caret move, focus loss and finishComposingText). Build 46932667201 green; device IME rows pending clean-session QA.
kp-toastfix b504be5: dimmed fold arrow toast fires only for a real tap that starts in the gutter (slop and 500 ms like onTapped). Build 46933045558 green.
kp-nolog b80751e: removed the temporary git gutter diagnostic logs. Build 46933426235 green.
kp-gitwrap: git gutter bars draw with word wrap (stock layout rows, visible lines only per frame). Build 46943074845 green on kp-gw-a; wrap unit test ignored (poisons the shared Sora layout executor), device row GIT-WRAP covers it.
kp-testflake: S10Test idles the main looper until the layout is ready (fixes the recurring AIOOBE flake). Build 46951136652 green.
kp-gitclip: git bars and the deleted marker are clamped to the editor so a wrapped line straddling the top edge no longer bleeds into the tab strip. Build 46952938440 green; device row GIT-WRAP-CLIP frame clean (run 46954008721).
kp-imekeys: soft-keyboard letters/digits/space/Tab/multi-char KeyEvents type at every caret (stale Alt meta on virtual keyboard ignored). Build 46954996525 green; device rows IME-KEYS and IME-TAB show identical edits at both carets (run 46955845999).
kp-ux1: link screen Close and Remote radio disabled; menu dropdowns fit under the bar and scroll; Welcome shows once with never-show setting; settings apply live (55% panel, keyboard hidden); binary-file prompt for local and remote files; on-screen Close on big viewer and md preview. Build 46968005572 green; device rows run 46968879845 and 46970589898 (viewer and link Close verified).
kp-mcsel: multi-caret Shift+Arrow grows the primary and extra selections equally (primary used to lose its direction and shrink); status bar shows '(N selected) [K carets]' and refreshes on Esc/edits. Build 46973561828 green; device rows RT-MC and LTR control run 46974505681 (equal highlights, 'Ln 34, Col 10 (4 selected) [2 carets]'; Esc drops the carets tag).
kp-menucov: Command Palette (Ctrl+Shift+P) and Next/Previous Tab (Ctrl+Tab, Ctrl+Shift+Tab) now have Go menu entries; KeymapTest checks the main shortcuts show in a menu entry. Build 46977643382 green.
kp-exits: command palette, find/replace bar and go-to-line bar each have a vector Close button that returns to the editor (same as Esc); go-to-line hint kept on one line; compact find bar keeps its height. Build 46982784171 green; device runs 46981571768 and 46983485071.
- 2026-12-03 merged kp-touch (a8581ee): menu bar groups min 32dp, palette and settings rows taller; portrait Run fits. Build 46988834701 green; ux1/ux2 frames checked.
- 2026-12-03 merged kp-clip (editor overlays clipped to the editor rect; fold arrow no longer drawn into the menu row) and kp-landscape (55bb738: below 480dp landscape menu groups and tabs share one row, chrome 11.8%). Builds 46993760562 and 46994472720 green; main build dispatched.
- 2026-12-03 merged kp-menuscroll (5f470ae): the menu bar scrolls to the open group (F10/Alt+F and Left/Right cycling in portrait); chrome row tab gets an explicit width. Build 46997474739 green; ux2 frames menuscroll r4 (View) and r8 (Terminal) show the open group on screen.
- 2026-12-03 merged kp-inset: in landscape the menu bar ends at the Settings panel edge so the file tab stays visible beside it. Build 47000220427 green; ux2 run 47000728956 frames, chrome 11%.
- 2026-12-03 merged kp-tsserver: remote TypeScript LSP hands the typescript installed next to the language server over as initializationOptions.tsserver.path (the server exits at initialize without a tsserver), and the toast shows the server's own start error. Build 47037447297 green; lsp_rows run 47039926538: R12-DIAG PASS (Type 'string' is not assignable to type 'number' in Problems, squiggle on the line).
- 2026-12-03 merged kp-hoverfence (195769d): the hover panel drops lines that are only a markdown code fence (an inline fence keeps its code). Build 47043706446 green; lsp_rows run 47043638691 frame lsp-hover shows 'function add(a: number, b: number): number' without fences.
- 2026-12-03 merged kp-fencetag (b8e24ed): hover fence lines match any non-space tag (c++, objective-c, c#), test added. Build 47046809461 green (an earlier run hit a Maven fetch flake and one RtlScreenshotTest AIOOBE that passed on rerun).
- Remote tree (Alt+E, Ctrl+Shift+E) now switches the sidebar to Explorer so the server tree is never hidden behind another panel (kp-remote-explorer, build 47120513650 green).
- 2026-12-03 merged kp-treeprompt-focus: tree prompts (new, rename, delete, local and remote) return focus to the tree, so the phone-width sidebar stays open and j/k keep working. Build 47124880213 green; r04_rows run 47125891246 T04-TREEFOCUS PASS (frame r04-afterdel).
- terminal header: strip shows user@host during a live ssh session and 'local' again after exit (title is Compose state, was a plain var that never recomposed)
- remote files: member completion from the server-side language server (TypeScript/JavaScript/Go/Kotlin over SSH), synced before asking, transparent across server restarts
- 2026-12-03 merged kp-ime-restore: closing Settings restores the IME if it was up when the panel opened (DisposableEffect records the state from root window insets, onDispose posts focus + showSoftInput). Build 47144106503 green; batch4 run 47145090760 kpinset-ime-port-after frame shows the keyboard back over sp.py.
- 2026-12-03: git marks in wrap mode draw one rect per hunk (continuous bar through wrapped rows) - kp-gitmarks-rect; GIT-WRAP frames + perf green (gitmarks 5000-line diff 47ms, drawmarks 2-6ms/frame).
- 2026-12-03 completion-accept: Enter commits/Esc dismisses/Tab indents + selection guards; QA-signed (accept_rows 17/17 run 47172760385, qa_release 0 FAIL run 47175741289, build 47154745625 @ fd95f96)
- 2026-12-03 merged kp-completion-flip (QA-signed): completion popup flips above the caret when the IME leaves no room (flush at the caret row top, never under the status bar), below-caret popup never starts above the editor top, popup dismisses on rotation/IME resize, selected row derived from the popup text colour at 20% alpha (contrast in all 4 themes). Gate 47196096497/47199167777/47202142554 on builds 47194682527/47200155520 @ 8765819, accept_rows 17/17 run 47192063394, merge 3198e34
