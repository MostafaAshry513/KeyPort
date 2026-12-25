# KeyPort keymap

KeyPort is built for a hardware keyboard (Bluetooth or USB). Shortcuts are handled at the activity level, before any view sees the key, so they work the same wherever focus is. The app-level rows below have a command in the command palette (`Ctrl+Shift+P`) where one exists; the pane tables are keys their own pane answers, named by that pane's hint or by its shape, and most of them have no palette command.

On Android, "Ctrl" is the Control key. There is no Command/Meta mapping.

This file describes the keymap of the current `main` branch. Check the in-app command palette if a release differs.

Each pane answers its own keys, and this file lists the ones a pane cannot be used without: the file tree, the palette, the find bar, the diff view and the terminal each have a table below. For the rest, the panes that print their own hint are the ones to trust - the palette's hint line, the find bar's, the terminal's `help` and its copy-mode line, the diff view's footer and the big-file viewer's - and the two that print none take the keys their shape implies: arrows and Enter in the file tree, arrows, Space and PageUp/PageDown to scroll and Esc to leave in the Markdown preview. What follows is the app-level keymap: the chords that work wherever the focus is, plus the commands they run.

## Files and tabs

| Keys | Action |
| --- | --- |
| Ctrl+O | Open file(s) with the system picker |
| Ctrl+Shift+O | Open a folder as the project |
| Ctrl+N | New file |
| Ctrl+S | Save |
| Ctrl+Shift+S | Save as |
| Ctrl+W | Close tab (press twice to discard unsaved changes) |
| Ctrl+Shift+T | Reopen the last closed tab |
| Ctrl+Tab | Next tab |
| Ctrl+Shift+Tab | Previous tab |
| Alt+1 .. Alt+9 | Jump to tab 1 to 9 |
| Ctrl+Alt+S | Save every open tab |
| Ctrl+Alt+W | Close the other tabs |

## Navigation

| Keys | Action |
| --- | --- |
| Ctrl+P | Quick open: fuzzy file search in the project |
| Ctrl+Shift+P | Command palette |
| Ctrl+E | Recent files |
| Ctrl+G | Go to line |
| Ctrl+B | Show / hide the file tree |
| Ctrl+Shift+E | Focus the file tree |
| Ctrl+Shift+R | Browse server files over SFTP |
| Ctrl+Shift+F | Find in files |
| Ctrl+Shift+H | Replace in files, in the project folder |
| Alt+P | Quick-open remote file (after SSH connect) |
| Alt+G | Search remote files with grep (after SSH connect) |
| Alt+D | Diff view: the open server file's working tree against HEAD (read-only) |
| Alt+E | Show the server folder in the sidebar, and back (after SSH connect) |
| Ctrl+Shift+G | Git status / changes in remote repository |
| Ctrl+Shift+M | Problems |
| F12 / Shift+F12 | Python definition / references |
| Ctrl+Shift+Y | Python type definition |
| F2 | Rename Python symbol |
| F9 | Toggle breakpoint on the caret line (Python, red dot in the gutter) |
| Ctrl+F5 | Run current Python file under pdb in the server terminal (breakpoints applied, then continue) |
| F5 | Run the current file in the server terminal |
| Shift+F5 | Rerun the last run |
| F10 / Alt+F | Open the menu bar (Alt+Shift+F is Format document, not this). In a live pdb session sitting at its prompt: pdb next instead |
| F11 / Shift+F11 | pdb step into / return (outside a session they say how to start one) |
| F6 / Shift+F6 | Focus the next / previous part: file tree, panel, editor, terminal. In a live pdb session sitting at its prompt: pdb continue / quit instead |
| Alt+O | Symbol outline |
| Alt+Shift+F | Format Python document |
| Ctrl+, | Open settings.json |
| Ctrl+K Ctrl+S | Open keybindings.json |
| Ctrl+Shift+\\ | Jump to matching bracket |

Line endings and encoding are in the command palette, not on a chord.

## Editing

| Keys | Action |
| --- | --- |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Ctrl+Shift+Z | Redo, the same as Ctrl+Y |
| Ctrl+A, Ctrl+C, Ctrl+X, Ctrl+V | Select all, copy, cut, paste |
| Ctrl+/ | Toggle line comment (Python, shell, Kotlin, Java, JavaScript, C/C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile) |
| Ctrl+D | Select next occurrence |
| Ctrl+L | Select line |
| Ctrl+Shift+K | Delete line |
| Ctrl+Shift+D | Duplicate the line(s) |
| Alt+Up / Alt+Down | Move line(s) up / down |
| Shift+Alt+Up / Shift+Alt+Down | Duplicate line(s) |
| Ctrl+Enter / Ctrl+Shift+Enter | Insert a line below / above the caret (in the find bar, Ctrl+Enter is replace all) |
| Ctrl+] / Ctrl+[ | Indent / outdent |
| Shift+Tab | Outdent the selection or the line |
| Ctrl+Alt+Up / Ctrl+Alt+Down | Add a cursor above / below (Esc clears the extra cursors) |
| Ctrl+Alt+] | Select the enclosing brackets, and again to grow the selection |
| Ctrl+Shift+[ | Fold the innermost block around the caret (needs word wrap off) |
| Ctrl+Shift+] | Unfold the fold on the caret line |
| Ctrl+Space | Trigger the completion popup |

Each line command is a single undo step.

## View

| Keys | Action |
| --- | --- |
| Ctrl+= / Ctrl+- | Zoom in / out |
| Alt+Z | Toggle word wrap |
| Ctrl+Alt+T | Cycle color theme (darcula, ayu-dark, solarized_dark, quietlight) |
| Ctrl+` | Focus terminal / return to editor |
| Ctrl+J | Show / hide terminal panel |
| Ctrl+\\ | Split the editor, or close the split |
| Ctrl+1 / Ctrl+2 | Focus the left / right pane of a split |
| Ctrl+Shift+V | Markdown preview (Esc closes) |
| Alt+H | Python hover documentation |
| Alt+F8 | Next problem in this file (squiggle from the checker or the language server) |
| Alt+Shift+F8 | Previous problem in this file |
| F8 | The error list from the terminal, with Enter jumping to the line it names (editor focus) |
| Ctrl+T | Go to a symbol (class, function, heading) anywhere in the project |

## Find and replace

Open with `Ctrl+F` (find) or `Ctrl+H` (find and replace).

| Keys | Action |
| --- | --- |
| Ctrl+F / Ctrl+H | Open the find bar / the find-and-replace bar |
| Enter / Shift+Enter | Next / previous match |
| Tab | Switch between the find and replace fields |
| Ctrl+Enter | Replace all (in the editor, Ctrl+Enter inserts a line below the caret) |
| Alt+C | Toggle case sensitivity |
| Alt+R | Toggle regular expressions |
| Esc | Close the bar |

## File tree (after Ctrl+Shift+E)

| Keys | Action |
| --- | --- |
| Down or J / Up or K | Move selection |
| Right / Left | Expand / collapse folder (Left on a file selects its parent) |
| Enter or Space | Open file / toggle folder |
| Esc | Back to the editor |

## Palette (Ctrl+P, Ctrl+Shift+P, Ctrl+Shift+F, Ctrl+Shift+R)

| Keys | Action |
| --- | --- |
| Type | Filter the list |
| Up / Down, or Ctrl+N | Move selection |
| Enter | Run / open the selected item |
| Esc | Cancel |

The palette includes files (`Ctrl+P`), commands (`Ctrl+Shift+P`), local search (`Ctrl+Shift+F`), remote browse (`Ctrl+Shift+R`), remote quick-open (`Alt+P`), remote grep (`Alt+G`), Git status (`Ctrl+Shift+G`) and Problems (`Ctrl+Shift+M`). Remote actions need an SSH connection.

## Diff view (Alt+D)

The working tree of the open server file against HEAD, as git prints it: context lines, `+` and `-` markers, both line numbers, and git's notes for a binary file or a missing final newline. It reads only, and it needs a file from the SSH server folder, because a local folder has no git.

| Keys | Action |
| --- | --- |
| Alt+D | Open the diff view of the active file (opens it again to re-read; editor focus only, so the terminal keeps Alt+D for readline kill-word) |
| J / K, Down / Up | Scroll one row |
| PageDown / PageUp, Space | Scroll one page |
| L / H, Right / Left | Pan a line wider than the screen |
| Home / End | First / last row |
| N / Shift+N | Jump to the next / previous change |
| Ctrl+R | Re-read HEAD without closing the pane |
| Esc or Q | Close the pane |

The pane also refreshes itself after the file is saved.

## Terminal

| Keys | Action |
| --- | --- |
| Ctrl+` | Return to the editor |
| Ctrl+Shift+V | Paste |
| Ctrl+Shift+C | Copy the screen contents |
| Shift+PageUp / Shift+PageDown | Scroll |
| Ctrl+Shift+` | New terminal, as its own tab |
| Ctrl+Shift+W | Close the terminal |
| Ctrl+PgUp / Ctrl+PgDn | Previous / next terminal |
| Ctrl+Shift+M, or Ctrl+Shift+Space | Copy mode: arrows move, Space or V starts the selection, Enter or Y copies it, / searches the scrollback, N and Shift+N step through the matches, G and Shift+G jump to the bottom and top, Esc leaves |
| Ctrl+Shift+F | Copy mode with the scrollback search already open |

Terminal commands: `ssh user@host[:port]`, `ssh` (reconnect to the last target), `key` (show and copy the public key), `forget` (forget the pinned host key), `help`.

## Added after the first draft
- Ctrl+J show/hide terminal panel. Ctrl+` moves focus between editor and terminal.
- Ctrl+Shift+P command palette, Ctrl+Shift+F find in files, Ctrl+Shift+M problems, Ctrl+Shift+G git (server repo), Ctrl+Shift+R server files (SFTP), Alt+P / Alt+G server quick open / grep.
- Ctrl+/ comment, Alt+Up/Down move line, Shift+Alt+Up/Down duplicate, Ctrl+Shift+K delete line, Ctrl+] / Ctrl+[ indent, Ctrl+D next occurrence, Ctrl+L select line, Alt+Z wrap, Ctrl+= / Ctrl+- zoom.
- Tab expands a snippet prefix (Python, Kotlin, JS) and jumps between tab stops; Esc ends the snippet.
- Ctrl+Shift+V Markdown preview (Esc closes). Alt+H Python hover docs.

## Whose chord it is: global and editor-scope

A chord is either global, meaning it acts on the app, the session or the workspace and is answered wherever the focus
is, or editor-scope, meaning it needs a caret or a buffer. The split is written once, in `Keymap.EDITOR_SCOPED`
(Settings.kt), and two things derive from it: `ChordScope.route` (the panel and tree route in `dispatchKeyEvent`) and
the fourth column of `tools/qa/keymap_defaults.txt`, which `gen_keymap_defaults.py` parses out of that set. A chord
cannot be added to the table without a scope, and the row and the route cannot disagree because they read one list.

The panel and the tree used to be a wall: any key no earlier branch claimed was consumed there, so a bound global
chord died in silence. Now a global chord runs through the same command table the palette uses, and an editor chord is
kept by the pane and logged as `keymap pane-keeps chord=<c> cmd=<id> why=editor-scope` - the pane cannot act on it, and
the line says that rather than leaving `result=none` to mean both "deliberately left" and "never bound".

Two commands resolve their subject rather than assume it: F5 and Ctrl+F5 run the open document when there is one, and
otherwise the tree's selected file, which they open first and then run (`run.treefile` / `debug.treefile`). A folder,
an empty selection, or the remote tree - whose rows have no local path to open - falls through to the command's own
refusal instead of running something nobody chose.

## Every key a row must prove says so on the log

A feature a person can trigger with a key has to be observable from logcat, without changing what they see. This is
a design property of the app, not a favour to the QA lane. A row that cannot read what happened either calls the
cell NO-SIGNAL or presses until the toast fades and guesses, and both have hidden real defects for weeks: F9, F11,
Shift+F11 and Ctrl+Shift+Y were bound, listed and dead; a hand-written branch that worked logged `result=none`,
which was the same reading a dead chord gave.

What a line carries:

- that it happened, in one line, and what it did: `keymap run=<id>`, `bp line=N set|cleared file=<name>`,
  `debug.pdb start|live|fail reason=<why>`, `run.entry`, `panel key code=... -> <did>`.
- ids and counts, not content: a command id, a file name or path, a line number, a transport and its address, a
  count of breakpoints.
- every exit, including refusals. A key that does nothing says the state it landed in, because "no line at all" and
  "a line saying it failed" are different facts and only one of them is a defect.

What a line must never carry: file text or a buffer, the user's keystrokes beyond the chord itself, a terminal or
pdb transcript, anything they typed. Logcat is evidence we quote.

Use `android.util.Log.i("KeyPort", ...)` only. An instrument may not change what a person sees or how many records
a row can count: `say()` sets the status line and writes a said record, so it belongs to what the app tells the
user, never to an instrument.
