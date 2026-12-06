# Status-line ids

`op=status result=said id=<id> detail=<wording>` is written to logcat (tag `KeyPortLsp`, debug builds only) by
every site that answers on the status line instead of a toast. A row asserts the **id**: it says which command
answered, and it survives a wording change. A human reading logcat gets the sentence after `detail=`.

Two naming rules, so the vocabulary does not drift:

- `op` says what happened (`def`, `refs`, `bracket`, `status`). `id` says which site said it (`fold.none`). Never
  collapse the two into one field.
- Ids are dot-separated `feature.case`, and there is **one id per site**, not per message: `runner.none` covers
  both places that report a missing runner, and `git.norepo` covers all three git commands.

**Adding a site means adding a row here in the same commit.** An id that exists only at its call site is one the
next person has to read the code to find, and one that will be duplicated by accident.

| id | where | says |
| --- | --- | --- |
| fold.none | MainActivity.foldHere | No block to fold here |
| fold.nothing | MainActivity.unfoldHere | Nothing folded on this line |
| block.none | MainActivity.selectBlock | No enclosing block |
| tree.deleted | MainActivity (tree delete, open tabs kept) | the file was deleted and which tabs still hold unsaved text |
| runner.none | MainActivity.runCurrentFile (two sites) | No runner for <file>. Add a task in tasks.json |
| pdb.notdebug | MainActivity.pdbKey | Not debugging. Ctrl+F5 starts pdb |
| rerun.nothing | MainActivity.rerunLast | Nothing to rerun yet |
| term.noloc | MainActivity.showTerminalErrors | No file:line locations in the terminal output |
| link.noroom | MainActivity.showLinkedDevices | No room is open - pair devices first |
| link.nodev | MainActivity.showLinkedDevices | No devices linked. Room code: <code> |
| pane.nosplit | MainActivity.focusPane | No split. Ctrl+\ splits the editor |
| bracket.enclose-none | MainActivity.selectEnclosingBrackets | No enclosing brackets |
| bracket.jump-none | MainActivity.jumpBracket | No matching bracket |
| outline.nosyms | MainActivity.outline | No symbols found |
| lsp.nodef | MainActivity.lspDefinition | No definition found |
| lsp.norefs | MainActivity.lspReferences | No references |
| lsp.nosyms | MainActivity.lspOutline | No symbols |
| lsp.noformat | MainActivity.lspFormat | Nothing to format (or no formatter) |
| git.norepo | MainActivity.noRepo (three git commands) | Not in a git repo |
| git.nobranches | MainActivity.gitBranches | No branches (not a git repo?) |
| git.nocommits | MainActivity.gitLogList | No commits (not a git repo?) |
| git.nochanges | MainActivity.gitHunks | No changes vs HEAD |
| plan.nomatch | MainActivity.buildPlan | No matches (n files skipped: binary, huge or unreadable) |
| plan.nosel | MainActivity.applyPlan | Nothing selected |
| undo.nothing | MainActivity.undoReplace | Nothing to undo |
| recent.nofiles | MainActivity.showRecentFiles | No recent files |
| recent.nofolders | MainActivity.showRecentFolders | No recent folders |

A row that needs to know the line is being written at all checks `channel=ready`, which the app logs once at
startup on the same tag. Without it, "no id appeared" cannot be told apart from "this APK has no instrumentation".
