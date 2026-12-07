# R03 rows: the tab clauses

`tree_rows.sh` already asserts the tree operations against the filesystem - `fa.txt` gone, `fb.txt` there, `da/`
gone - and every one of those rows passes a build that renames the file on disk and leaves the open tab showing
the old name, or closes the tab of a file it just deleted. Those are the states a user keeps typing into. These
rows assert the screen instead, and they duplicate nothing in `tree_rows.sh`.

New files only: `r03_tab_rows.sh`, `r03_tab_assert.py`, `r03_tab_assert_test.py`. No app code, no gate script.

| Row | Claim | Signal | Assumption |
| --- | --- | --- | --- |
| R03-TABRENAME | F2 on an open file updates its tab | the old name is nowhere on screen, and the new name appears exactly once per place that shows it - one tab plus one tree row, the tree counted by whether the workspace root label is on screen | **a tab node's whole text is the file name** (with an optional dirty bullet), so a toast sentence that mentions the name does not count as a second tab |
| R03-EXPAND | r refreshes without collapsing what was expanded | the folder's child is visible before the refresh and still visible after, and the externally created file appears | a child of an expanded folder renders as its own node, so no state description is needed to read it |
| R03-DELOPEN | deleting an open file keeps its tab and the editor's caret | the file's name is still a node after the delete and a caret reading is on screen, and the file is gone from disk | the deleted file no longer appears in the tree, so a surviving name can only be the tab |
| R03-DELOPEN-SAY | it says the open tab keeps its unsaved text | **manual**: `del-after.png` | an Android toast is not in the accessibility tree, so this cannot be a dump assertion; it becomes a real row if the message ever moves to the status line |

## The control

`tools/qa/mutations/tree-noop.patch` is the build these rows must go red on. Three hunks, one per row:

| Hunk | Row it turns red | How it shows |
| --- | --- | --- |
| `treeRename` returns early | R03-TABRENAME | no rename prompt, so the tab keeps the old name |
| `treeDelete` returns early | R03-DELOPEN | no delete prompt, and the file is still on disk |
| `refresh` drops the expanded set | R03-EXPAND | the expanded folder's child disappears from the tree |

Applicability is proven with `git apply --check` against 4860fbd. It is not compiled here; the always-true
condition is the idiom `split-focus-off.patch` already uses, so it is a warning in this project rather than an
error, and a compile problem would surface at the runner as a build error.

The precondition is a second, cheaper control and it is asserted rather than assumed: the rename prompt must name
the selected file, the folder's child must be visible before the refresh, the delete prompt must name the file.
A precondition proves the setup; only the mutation build proves the row can fail for the reason it exists.

## Self-test

```
python3 tools/qa/r03_tab_assert_test.py -v     # 13 tests, all green
```

Each verdict is fed the screen an honest run produces and the screen the broken build produces: a stale tab, a
rename that closed the tab, a tab with the dirty bullet, a sidebar-closed phone width, a refresh that collapsed
the folder, a refresh that never happened, a folder that was never expanded, a tab that vanished with the file.

## Device run

`qa-split.yml`, `script=r03_tab_rows.sh`, an installed APK. Not run on any device yet; the assumptions in the
table are what a red row should be read against first.
