# Every command without a default chord, and the decision behind it

`cmdIds` holds 110 commands. 90 carry a default chord. The other 20 have no chord, and this file is where each of
them stops being a gap and becomes a decision with a reason.

The point is the sentence: "20 commands ship with no default chord" reads as twenty oversights, and it is not. It
is twelve that belong in the palette, four that are surfaces rather than commands, and four that cannot be bound
until multi-caret is on main. Nobody has to remember that: `tools/qa/keymap_decisions_check.py` fails when a
command loses its chord and gains no line here, when a line names a command that now has a chord, and when a
decision is not one of the three words below. A command that gets a chord must leave this table in the same
commit, which is the point: the table cannot rot into a list of things that used to be true.

This table used to carry thirty-nine rows, nineteen of them saying "the chord exists on `keymap/default-chords`,
not on this tree". Those nineteen landed with that branch and left the table in the same commit, because the check
refused to let them stay: they had chords, so their lines were lies about the tree. That is the mechanism working
on its own first real test rather than on a hypothetical one.

## The three decisions

- **`palette-only`** - no chord, deliberately. Reachable by name from the palette, which is the right cost for
  something a hand reaches for once a week; `runCmdId` writes `keymap cmd-run=<id>` so the palette path is
  witnessed for all of them at once.
- **`no-key`** - no chord, and no chord would be right. A settings page, a read-only list, a JSON file. These are
  surfaces a person opens, not commands a hand fires mid-edit.
- **`blocked`** - no chord because the command does not work yet. The four multi-caret ids wait for
  `features/multi-caret` to land; binding them now would be a key on a command that refuses.

## The table

| command | decision | reason |
|---|---|---|
| `edit.sortAsc` | palette-only | a sort you do once in a while, and sortBlock already has a function-level self-test |
| `edit.sortDesc` | palette-only | same as sortAsc, and the pair belongs together in the palette |
| `edit.upper` | palette-only | a case transform, reached from the palette; changeCase has no self-test yet, which is a separate item |
| `edit.lower` | palette-only | same as upper, and a lowercase transform is even rarer than uppercase |
| `file.closeAll` | palette-only | destructive and rare: a chord makes an accidental press expensive |
| `file.revert` | palette-only | throws away work; it should cost a deliberate palette visit, not a chord |
| `search.undoReplace` | palette-only | an undo of an undo, used minutes after the replace, not during it |
| `remote.replaceInFiles` | palette-only | a batch over a remote tree, started deliberately |
| `go.selectBlock` | palette-only | useful, but the block is usually already under a hand on the arrow keys |
| `debug.next` | palette-only | answered inside the pdb prompt by DebugKeys, which DebugKeysTest already proves; a chord here would fight the prompt |
| `debug.continue` | palette-only | same as debug.next: the pdb prompt owns these keys |
| `debug.quit` | palette-only | same as debug.next, and Shift+F6 inside pdb is the deliberate route |
| `settings.ui` | no-key | a page, opened from the menu; nobody fires a settings page mid-edit |
| `settings.defaultKeybindings` | no-key | a read-only list you read once and then edit in keybindings.json |
| `task.run` | no-key | the task list is a surface; the tasks themselves get their own chords once chosen |
| `task.edit` | no-key | it opens tasks.json, which is a file, not a command |
| `edit.addNextOccurrence` | blocked | multi-caret is not on main; binding it now puts a key on a command that refuses |
| `edit.addCursorBelow` | blocked | same: the Ctrl+Alt+Down branch is multiKey and refuses while multi-caret is off |
| `edit.addCursorAbove` | blocked | same: the Ctrl+Alt+Up branch is multiKey and refuses while multi-caret is off |
| `edit.clearCursors` | blocked | nothing to clear until multi-caret lands, and no palette entry can name it either |
