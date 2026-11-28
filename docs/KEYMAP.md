# KeyPort keymap

KeyPort is built for a hardware keyboard (Bluetooth or USB). Shortcuts are handled at the activity level, before any view sees the key, so they work the same wherever focus is. Everything below also appears in the command palette (`Ctrl+Shift+P`) where it has a command.

On Android, "Ctrl" is the Control key. There is no Command/Meta mapping.

This file describes the keymap of the current `main` branch. Check the in-app command palette if a release differs.

## Files and tabs

| Keys | Action |
| --- | --- |
| Ctrl+O | Open file(s) with the system picker |
| Ctrl+Shift+O | Open a folder as the project |
| Ctrl+N | New file |
| Ctrl+S | Save |
| Ctrl+Shift+S | Save as |
| Ctrl+W | Close tab (press twice to discard unsaved changes) |
| Ctrl+Tab | Next tab |
| Ctrl+Shift+Tab | Previous tab |
| Alt+1 .. Alt+9 | Jump to tab 1 to 9 |

## Navigation

| Keys | Action |
| --- | --- |
| Ctrl+P | Quick open: fuzzy file search in the project |
| Ctrl+Shift+P | Command palette |
| Ctrl+G | Go to line |
| Ctrl+B | Show / hide the file tree |
| Ctrl+Shift+E | Focus the file tree |
| Ctrl+Shift+R | Browse server files over SFTP |
| Ctrl+Shift+F | Find in files |
| Alt+P | Quick open a remote file (after connecting) |
| Alt+G | Search remote files with grep (after connecting) |
| Ctrl+Shift+G | Git status / changes (inside a remote repository) |
| Ctrl+Shift+M | Problems |

## Editing

| Keys | Action |
| --- | --- |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Ctrl+A, Ctrl+C, Ctrl+X, Ctrl+V | Select all, copy, cut, paste |
| Ctrl+/ | Toggle line comment (Python, shell, Kotlin, Java, JavaScript, C/C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile) |
| Ctrl+D | Select next occurrence |
| Ctrl+L | Select line |
| Ctrl+Shift+K | Delete line |
| Alt+Up / Alt+Down | Move line(s) up / down |
| Shift+Alt+Up / Shift+Alt+Down | Duplicate line(s) |
| Ctrl+] / Ctrl+[ | Indent / outdent |

Each line command is a single undo step.

## View

| Keys | Action |
| --- | --- |
| Ctrl+= / Ctrl+- | Zoom in / out |
| Alt+Z | Toggle word wrap |
| Ctrl+Alt+T | Cycle color theme (darcula, ayu-dark, solarized_dark, quietlight) |
| Ctrl+` | Show / hide the terminal |

## Find and replace

Open with `Ctrl+F` (find) or `Ctrl+H` (find and replace).

| Keys | Action |
| --- | --- |
| Enter / Shift+Enter | Next / previous match |
| Tab | Switch between the find and replace fields |
| Ctrl+Enter | Replace all |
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

The palette has modes for files (`Ctrl+P`), commands (`Ctrl+Shift+P`), local search (`Ctrl+Shift+F`), remote browsing (`Ctrl+Shift+R`), remote quick-open (`Alt+P`), remote grep (`Alt+G`), Git status (`Ctrl+Shift+G`) and diagnostics (`Ctrl+Shift+M`). Remote shortcuts need an active SSH connection.

## Terminal

| Keys | Action |
| --- | --- |
| Ctrl+` | Return to the editor |
| Ctrl+Shift+V | Paste |
| Ctrl+Shift+C | Copy the screen contents |
| Shift+PageUp / Shift+PageDown | Scroll |

Terminal commands: `ssh user@host[:port]`, `ssh` (reconnect to the last target), `key` (show and copy the public key), `forget` (forget the pinned host key), `help`.

## Not bound yet

LSP actions (go to definition, hover, rename) and diagnostics navigation are not part of the keymap on `main` yet. They will be listed here when they ship.

## Remote and Git commands

These actions are available from the command palette after an SSH connection: `Remote: Disconnect SFTP`, `File: Toggle Auto Save (on focus loss)`, `Git: Commit All Tracked`, `Git: Pull`, `Git: Push`, `Git: Log`, and `Git: Diff Current File`. Remote autosave on focus loss applies only to local files; remote file saves still use Ctrl+S.
