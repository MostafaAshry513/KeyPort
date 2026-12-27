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
| problems.none | MainActivity.problemStep | No problems in this file |
| problems.pending | MainActivity.problemStep | Checking this file, press again |
| problems.step | MainActivity.problemStep | n of m: line L:C <message> |
| lsp.parse | MainActivity.sayNoAnswer | This file does not parse: line N: <message> |
| lsp.notsent | MainActivity.sayNoAnswer | No answer: the language server was not given this document |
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
| session.restored | MainActivity (restore path) | **REQUIRED, NOT YET EMITTED.** One line per restored tab, `uri=<the URI it put back>`. A restore that puts back one of three tabs must be visible as one line, not a summary count. Read by PERSIST-REOPEN and PERSIST-UNSAVED. |
| file.saved | MainActivity save path | **REQUIRED, NOT YET EMITTED.** `path=<the path written> bytes=<n>`. Without `bytes=` a save that wrote nothing is indistinguishable from one that wrote the file, and the hash is unchanged in both cases. Read by ENC-ROUNDTRIP and ENC-REMOTE. |
| file.capped | MainActivity open path | **REQUIRED, NOT YET EMITTED.** `loaded=<n> cap=<n> size=<n>`, all three required: `size=` is what makes "loaded == cap" a claim that can fail. Read by BIG-CAP. |
| file.window | MainActivity window/viewer path | **REQUIRED, NOT YET EMITTED.** `from=<first line> to=<last line> total=<file's line count>`. Without `total=` a go-to-line target cannot be checked against a file that has that many lines. Read by BIG-SCROLL. |
| file.readonly | MainActivity edit path | **REQUIRED, NOT YET EMITTED.** `path=<the file refused>`. Read by BIG-NO-EDIT, after the keystroke is proven to have landed by the `dpad-key` line. |
| edit.duplicateSelection | MainActivity palette and router (two sites) | Select text to duplicate |
| edit.altClick | MainActivity (KpEditor.onCaretRefused) | the Alt+Click refusal reason (`the last caret stays`, `the click is inside a selection`, `the click is outside the document`) |

A row that needs to know the line is being written at all checks `channel=ready`, which the app logs once at
startup on the same tag. Without it, "no id appeared" cannot be told apart from "this APK has no instrumentation".
