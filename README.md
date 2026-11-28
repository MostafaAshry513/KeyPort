# KeyPort

A keyboard-first native Android IDE. Work in progress. No Termux, no WebView.

Built on [Sora Editor](https://github.com/Rosemoe/sora-editor). Debug APKs are on the Releases page and in the Actions artifacts.

## Shortcuts

| Keys | Action |
| --- | --- |
| Ctrl+O | Open file(s) |
| Ctrl+N | New file |
| Ctrl+S / Ctrl+Shift+S | Save / Save as |
| Ctrl+W | Close tab (press twice to discard unsaved changes) |
| Ctrl+Tab / Ctrl+Shift+Tab | Next / previous tab |
| Alt+1 .. Alt+9 | Jump to tab |
| Ctrl+Alt+T | Cycle theme |
| Ctrl+Shift+O | Open a folder (project) |
| Ctrl+B | Show / hide the file tree |
| Ctrl+Shift+E | Focus the file tree (arrows or J/K move, Right/Left expand/collapse, Enter opens, Esc back to editor) |
| Ctrl+F / Ctrl+H | Find / find and replace (Enter next, Shift+Enter previous, Tab switches field, Ctrl+Enter replace all, Alt+C case, Alt+R regex, Esc closes) |
| Ctrl+G | Go to line |
| Ctrl+P | Quick open: type part of a file name, Up/Down or Ctrl+N pick, Enter opens, Esc cancels |
| Ctrl+Z / Ctrl+Y, Ctrl+A/C/X/V | Undo, redo, select all, copy, cut, paste (editor built-ins) |

## Roadmap (by importance)

1. Dark theme and syntax colors (done: darcula default, 4 themes, 10 languages)
2. Tabs and multi-file (done)
3. File tree and quick-open (Ctrl+P) (done)
4. Find / replace, go to line (done)
5. Smart completion (Python via jedi embedded with Chaquopy: done; other languages later)
6. In-app terminal and SSH to a server
7. Remote projects over SSH/SFTP, git, command palette
