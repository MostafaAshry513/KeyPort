# MERGE-CONFLICTS — origin/main into features/next (2026-12-28)

**A step is done only when the artefact exists in the repository.** Everything below is marked with the commit that carries it, or
marked **open, in the working tree**.

Merge commit **`fc08b5d8`** (published): parents **`7b1bbb9b`** (branch) and **`6288db7f`** (`origin/main` at merge time).

## Correction to the earlier version of this file

It said the tripled Ctrl+D KDoc in `KpEditor.kt` had been "applied inside the merge commit". It had not: `fc08b5d8` is published
**with the triple still in it**. The repair is `c4476aaf` (below). The earlier sentence asserted a state that did not exist, in the
file a future reader trusts; this is the corrected record.

## The seven conflicted files, what each resolution did and why

1. **EditOps.kt** — branch: multi-caret `changeCase`, `duplicateSelection` with the snapshot fix, case transforms. main: `recase` /
   `recaseEndColumn` and `changeCase` refactored onto them. Resolution: main's helpers kept **and used**, the branch's batch path kept
   in front guarded by `extras.isNotEmpty()`; the branch's `duplicateSelection` kept because it is main's behaviour plus the snapshot
   of the copy's end before the insert and `ensureSelectionVisible()`. Proven reachable by `CaseSingleCaretTest` (`0f6839bf`).
2. **KpEditor.kt** — branch: shrink/expand/select-all/duplicate/delete/move, `deleteWord`, Alt+Click touch. main: one comment line.
   Resolution: both kept. The KDoc join tripled that line; repaired in `c4476aaf`.
3. **MdOutline.kt** (add/add) — branch: `headings`/`outline` (copy the headings). main: `entries`/`text`/`indent` (pane item index).
   Resolution: one object carrying both APIs.
4. **MdOutlineTest.kt** (add/add) — branch 5 tests, main 6. Resolution: one class, 11 tests.
5. **DiagnosticsDispatchTest.kt** — branch: checker-less list reduced (five scopes have checkers). main: older list plus
   `source.makefile`. Resolution: main's makefile entry kept, the branch's coverage kept.
6. **MainActivity.kt** — the attribution audit below.
7. **tools/qa/keymap_defaults.txt** — regenerated from the merged `Keymap.DEFAULTS` (91 bindings), not hand-merged.

## Steps, with the commit that carries each

| step | status | sha |
| --- | --- | --- |
| 1. merge live main into the branch first | **committed** | `e3f9b676` — parents `fc08b5d8` + **`d10a4dcc`** (the sha it actually merged; main had moved past `f6de8009`) |
| 2. Ctrl+D KDoc repair, as a merge-resolution repair | **committed** | `c4476aaf` — one copy, own line, rationale intact. **Not** in `fc08b5d8` |
| 3. single-caret test for `changeCase` | **committed** | `0f6839bf` — `CaseSingleCaretTest`, 2 tests |
| 4. MainActivity attribution audit | **committed** | written into this document (below), not a placeholder |
| 5. second parent corrected to `6288db7f` | **committed** | this document and the report |

## MainActivity.kt — attribution audit (step 4)

Merged file vs `origin/main`: **4178** added lines. **3895** attributable to a branch commit; **283** merge-authored — the `Cmd` convenience constructor and the `id = "..."` injected into shared rows — which the supervisor approved as the smaller, reversible way to keep both sides expressible.

### The 226 commits that touched MainActivity.kt, by sha (oldest first)

```
0dae1a98 editor: duplicate the current selection from the palette
524622f7 editor: Alt+Click toggles a caret on the same line
9cae4f9c editor: a file's own indentation can be read off the file and adopted
d3d02d1a editor: a file's indentation can be converted to spaces or to tabs, as one undo step
7ce099a6 editor: copy the active file's path, or its path inside the open folder
c65f6d1c editor: find can match whole words only, in the editor and on the server
b4a6bf53 editor: go to line accepts the Ln:Col a log prints, not just a line number
011fee85 editor: Ctrl+C and Ctrl+X copy and cut the line when nothing is selected
222b917c editor: Ctrl+Backspace and Ctrl+Delete delete a word at every caret
80de5395 editor: a clipboard history, for a phone whose clipboard holds one thing
02c452f3 editor: replace all asks first, with the count and the text it would write
7d66d3f8 editor: select all occurrences puts a caret on every match
80d249f9 editor: expand selection grows a caret to its word, its brackets, its line, then the file
66f1b726 editor: shrink selection walks back down the ladder expand climbs
caf57edb editor: Delete Line deletes at every caret, one line per caret
5bb63e54 editor: Duplicate Line copies every caret's line, each one below itself
df63b923 editor: Move Line Up/Down moves every caret's block, in an order that cannot scramble itself
a78880c9 editor: copy a line reference in the path:line:col shape tools print
56d73aeb editor: copy the folder the open file sits in
7b1e77cf editor: the recent list tells two files with the same name apart
060feaa3 editor: quick open breaks a tie by recency, not by the shorter path
128985a5 editor: the recent folders list tells two folders with the same name apart
f4f1731b editor: a terminal interrupt, for a phone with no Ctrl key
b8d5a827 editor: copy the terminal's output in one command, without the blank tail
4c3d8df8 editor: find in the terminal's output, and get the line that said it
67add109 editor: a problems row names the checker that spoke
8bc21ad5 editor: the problems list puts errors above warnings
104d5dee editor: picking a problems row lands on its column, not just its line
5faeb562 editor: the problems palette says how many errors and warnings before you scroll
84d1a0d8 editor: find in the terminal can walk to the next match
84ac1b5d editor: convert indentation in just the selected lines
87efa764 editor: delete a word from the palette, for a phone with no Ctrl key
1ab960fb editor: delete to the end or start of the line, at every caret
53205bd6 editor: go to the start or end of the file from the palette
75a3a3a0 editor: remove duplicate lines from the selection or the whole file
4fb63afb terminal: paste the clipboard from the palette, for a phone with no Ctrl+Shift+V
19985e1b editor: copy just the active file's name from the palette
4d06e2dc editor: reopen with every encoding the app can decode, not just two
24d2bfd1 editor: remove blank lines from the selection or the whole file
dea52943 editor: toggle a Markdown task checkbox at the caret without opening the preview
7947fb05 markdown: insert a table skeleton from the palette
805c5327 terminal: send EOF (Ctrl+D) from the palette, for a phone with no Ctrl key
e1a0a257 terminal: send Tab from the palette, for a phone keyboard with no Tab key
63fb81a9 editor: close every saved tab in one command, leaving unsaved buffers alone
10110629 editor: reverse the selected lines, or the whole file
93f5bfe4 terminal: send Escape from the palette, for a phone keyboard with no Esc key
8ad7897c editor: show completions from the palette, for a phone with no Ctrl+Space
7a6fe803 editor: reset zoom to the default size from the palette
8f61d2e8 explorer: reach new file, new folder, rename and delete from the palette
98ae227f remote: reach new file, new folder, rename and delete in the server tree from the palette
97ab5c3b editor: sort lines numerically, with values compared as decimals
aabaa4cd git: stage or unstage the current server file from the palette
95953c54 editor: strip ANSI escape codes from pasted terminal output
5e70fd96 editor: toggle the case of the selection or the word at the caret
d469a026 markdown: insert an inline link from the selected text and a URL
c7ee4ea5 editor: select from the caret to either end of its line
3755ffb8 explorer: copy the selected tree path and refresh the tree from the palette
f1d9c15e editor: copy the active file's folder name from the palette
b4f4468a markdown: insert an image from the selected alt text and a path or URL
6bd13c8e editor: jump to the next or previous blank line
0d518e31 editor: Edit Duplicate Selection follows main (Shift+Alt+D, word under caret when none selected)
2d1910c2 editor: copy the word under the caret from the palette
240f7923 terminal: send the four cursor keys from the palette, for a phone keyboard without arrows
1aa45761 editor: go to the start or the end of the caret's line from the palette
9e6f1c32 markdown: continue a task list with the next empty checkbox
bf36cebf markdown: wrap the selection in a fenced code block
6d3438d1 terminal: send Home and End to the line from the palette
8c4637ec find: toggle case sensitivity, regex and whole word from the palette
ccd9eccc terminal: send Ctrl+L to clear/redraw the screen from the palette
f96d6d77 find: edit the replacement text from the palette, for a phone with no Tab key
dc0a584a snippets: insert a language snippet from the palette and step its fields without Tab
a69da738 editor: clear extra cursors from the palette, for a phone with no Esc key
86978f43 editor: select the word under the caret from the palette
7e1ac9c8 editor: trim trailing whitespace in just the selected lines
afb126a6 editor: capitalize each word in the selection or at the caret
ae8406f8 editor: select a balanced bracket pair from the caret
b6090842 editor: close tabs to the right or left of the active tab
2f0866a2 editor: select from the caret to the start or end of the file
75122c59 terminal: delete a word or clear the input line from the palette (Ctrl+W / Ctrl+U)
a5efcf21 markdown: turn the caret line into a task item
982043be python: run pytest on the whole current test file from the palette
262264a0 terminal: find the previous match in the output from the palette
16d79743 python: run the Test class around the caret from the palette
db1cc215 explorer: collapse every expanded folder in the local or server tree
2171abbf editor: jump to the line and column copied on the clipboard
091b9530 search: find from the clipboard without typing the query
ff046da6 search: replace with the clipboard text without typing it into the bar
754f97db editor: delete to the start or end of the file at every caret
731e6a2d markdown: toggle bold or italic around the selection
2acc5a9c markdown: toggle inline code around the selection
8032e950 markdown: toggle strikethrough around the selection
55307a37 editor: pretty-print JSON from the palette, preserving scalar tokens
b070c7dd editor: minify JSON from the palette, preserving scalar tokens
620c5c78 editor: insert the current file's name or path at the caret
fa5858d2 search: find the clipboard text across files without retyping it
2e3ad0ee editor: encode or decode Base64 in the selection or word at the caret
64d7c630 editor: URL percent-encode or decode the selection from the palette
372a5182 editor: escape or unescape JSON string content in the selection
9272d0dc editor: toggle the final newline of the open document
28c45cad editor: jump to a line:column position selected in the buffer
ea277593 search: find inside the selected text, stepping to the next match with Enter
55ec699f search: find inside the selected text, stepping to the next match with Enter
292273c0 search: walk to the previous match inside the selected text
89d50b01 editor: copy the active file's path shell-quoted for a terminal
ec19cf9f terminal: start reverse history search (Ctrl+R) from the palette
093e63a5 python: insert the main guard at the end of the open script
30f8c6a0 python: insert the env shebang at the top of the open script
a305e26b editor: remove the brackets or quotes around the selection
5a5bf77c editor: put a cursor on every selected line
8c4896d3 editor: insert a date or date-and-time stamp at the caret
a6614ebf markdown: cycle the heading level of the selected lines
0a429747 terminal: delete to the end of the line (Ctrl+K) from the palette
72770b2b markdown: cycle the list marker of the selected lines
46520b74 markdown: turn the selected csv or tsv into a table
61ccc55c markdown: quote or unquote the selected lines
a4fe0070 markdown: copy the note as plain text
d21e6d6d terminal: yank the killed text back (Ctrl+Y) from the palette
1047ec2c editor: split the selection into lines at a delimiter
7d7bad11 editor: number the selected lines
70490a98 problems: copy the open document's problems as text
f364cfb9 editor: collapse a run of blank lines to one
341363f3 editor: select the paragraph at the caret
8034c785 markdown: link the selection to the url on the clipboard
fa8411ee search: replace all inside the selected text
bbb7ad1f editor: count the words and characters of the selection
82e39486 markdown: tick every task in the selection at once
c80edffe markdown: wrap a code block with a language tag
11f72519 markdown: insert a footnote marker and its definition
cc98196e file: copy the open file as a markdown link
8f74f3ca editor: duplicate or delete the paragraph at the caret
67c0ec20 editor: move the paragraph up or down
abc7e006 markdown: jump to the next or previous heading
a98ce978 markdown: select the whole section around the caret
5be2abaa editor: move the caret a paragraph at a time
71c11f3c search: find in files inside the open file's folder
02cbbe3c search: replace in files inside the open file's folder
6b6621b7 editor: keep only the lines that contain the selection
8b2afd58 editor: remove the lines that contain the selection
6f739b8a terminal: jump to either end of the scrollback
34eddd9c search: find in files for the selected text
1fa44d36 markdown: copy every link target in the note
98259f4f markdown: copy the note's headings as an outline
bd97f48d search: copy the last find-in-files results
2aa973b7 editor: copy the selection with its real line numbers
85c0c5c0 editor: copy the selection as a fenced code block
620c674a go: copy the file's outline as text
3219e0ad go: step to the next or previous symbol
5fd9e90a editor: collapse runs of spaces inside a line
88383228 file: copy this file's folder and its name without extension
c4cd0201 search: find in files matching a file-name pattern
44d59bac editor: grow the selection to whole lines
4cb1dc7a editor: wrap the selected lines as a json array
37a565fd editor: unwrap a json array of strings into lines
b4c2f47d settings: copy the effective settings as text
29da58b4 settings: copy the effective keybindings as text
5e9bda1c settings: copy the palette command list as text
564d0b1b editor: find the next occurrence of the selection
9d99d530 editor: find the previous occurrence of the selection
64daaf17 editor: count the occurrences of the selection
24ff45f9 editor: grow the selection one line at a time
1c31238b editor: drop the selection's last line
7e0977ae search: repeat the last find-in-files query
db276093 markdown: insert an empty task list of n items
95ee0f68 editor: trim the blank lines at the edges of a block
a092a24c markdown: insert a horizontal rule with its spacing
c8a2cdec terminal: suspend the foreground job (Ctrl+Z)
ef816987 editor: sort the selected lines by length
c3a19920 view: set the font size from the palette
aee9a90f settings: set the tab size from the palette
281bee5e settings: set the autosave delay from the palette
2f37c708 settings: toggle what the tab key inserts
e7745fb1 file: copy the selection's line range as a reference
29256823 editor: show the character codes of the selection
33315206 editor: alt+l selects whole lines
9d21bbaa tree: long-press a row for its own actions
acdaacca tree: copy a row's name without its extension; json: say why an array is refused
c067357d quick open: re-scan the folder when the file palette opens
9618b40a quick open: watch the list itself, and make every scan flip the flag
b1721477 quick open: the tree's own listing feeds the file list, append-only
94191b3f search: find in files for the word at the caret
f8d3360c editor: duplicate the selection n times
97eee638 editor: select a typed line range
b0175c94 file: copy the open tabs as text
6a310959 editor: insert a rule under the caret line
e12c1484 editor: join the selected lines with a chosen separator
f6bd2ba2 terminal: run the selected text in the shell
71be637f editor: collapse the selection to either end
3760c9d9 view: pick the colour theme from a list
94e75416 settings: pick the autosave mode from a list
dfa0a74e editor: flatten the selection to one line
60fcbd5d markdown: copy the selection as a quote
361ae907 terminal: beginning and end of line (ctrl+a, ctrl+e)
b5479491 search: find references to this file
a9db8e52 editor: ctrl+l selects whole lines, select line moves to alt+l
d55244d2 editor: unwrap a json array through EditOps, with a reason and no edit on refusal
bd5d062c editor: insert the file name as a comment in the language's own syntax
d1dc79c9 file: copy the open file's path as a file uri
d1c23779 search: confirm the scoped replace with its own count
20e7a3ba editor: sort lines naturally, numbers inside text as numbers
025b50bd editor: grow the selection to whole words
c58ca841 editor: transform the selection's case (camel, pascal, snake, kebab, constant)
2427ba4b editor: remove the indentation every selected line shares
7a339aba editor: wrap the selection in quotes, or take them off
58720116 editor: sort the words inside a line, and keep its commas where they are
7a4cea6d markdown: read a table back out as CSV, so it can go into a spreadsheet
d123d21e editor: join a column of values as a quoted list
948d3cd9 editor: strip HTML tags from the selection
9da7b030 editor: toggle the trailing comma on every selected line
f953ea01 editor: wrap the selection in brackets from the palette
71db8035 markdown: insert the empty table row under the caret's row
9a442395 markdown: insert an empty column to the right of the caret's cell
9244f76e editor: transform the selection to sentence case
6dea06f6 editor: remove the duplicate words inside a line
092284e4 markdown: delete the table row at the caret, with its newline
52c3566e markdown: delete the table column at the caret, from every row
1637629f editor: straighten the typographic quotes in the selection
f7cb8789 editor: remove the invisible characters pasted text carries
ecc3c9af editor: straighten the typographic dashes in the selection
f493debe editor: reverse the order of the words in the selection
fb40b62c editor: trim the whitespace at both ends of the selection
9886cc58 editor: number the selected lines from the number the reader types
d6bbf87c markdown: convert a column or a tag row into a bullet list
041ffe97 editor: curl the straight quotes in the selection
43cc24f7 editor: toggle the line numbers, and keep the choice
7b1bbb9b editor: trim the punctuation at the end of every selected line
fc08b5d8 merge origin/main into features/next: the keymap pair fix and everything main landed since this branch diverged
```

### Where each remaining difference came from (top contributors)

```
9cae4f9c   654 lines
011fee85   306 lines
d469a026   115 lines
dea52943    76 lines
731e6a2d    59 lines
5fd9e90a    58 lines
9a442395    56 lines
ea277593    45 lines
2427ba4b    41 lines
98ae227f    40 lines
dc0a584a    40 lines
46520b74    39 lines
fa5858d2    38 lines
9d21bbaa    36 lines
1047ec2c    32 lines
b4a6bf53    31 lines
fa8411ee    29 lines
02c452f3    29 lines
7a339aba    29 lines
3755ffb8    28 lines
d123d21e    28 lines
8f74f3ca    26 lines
982043be    24 lines
db1cc215    23 lines
f953ea01    23 lines
```

### The merge-authored lines, by kind

- **Cmd convenience constructor and its KDoc**: 3 lines
- **`id = "..."` injected into shared rows**: 109 lines
- **other**: 171 lines

## The tokenizer test: a finding, not a flake

`MdCodeTokenizerTest.everySpanStaysInsideTheBlockAndTheyAreInOrder` passes when run alone (4 s) and failed inside the full suite
twice — once on the clean checkout of `fc08b5d8` and once on the branch after the two follow-up commits. It is **not** order
dependence through shared state: the test builds a fresh `Registry()` and grammar per call (`java()`), and `MdCodeTokenizer` holds
no static, no cache and no companion state.

What it depends on is **wall-clock time**. `MdCodeTokenizer.tokenize` gives each line a `PER_LINE` budget of 50 ms and counts a line
as `stoppedEarly` when the grammar stops it; the tokenizer's own KDoc records that the **first** line of the first block costs about
148 ms because the grammar compiles its regular expressions on first use. The test then asserts `stoppedEarly == 0` for a three-line
class. So the assertion is a claim about how fast the machine was, not about the code: alone, the JIT and the load let the block fit;
inside a 2496-test suite the same block can be cut short.

**That is the product's property, not the test's.** `tokenize` returns different spans for the same input depending on elapsed time,
so a preview can colour part of a block on a loaded device and all of it on an idle one. It is bigger than this merge, it is main's
design (the budget and the test came from main), and it is recorded here rather than papered over. No fix was attempted inside the
merge.

## The number, stated both ways

- First run on a **clean checkout of `fc08b5d8`**: `2494 tests completed, 1 failed, 7 skipped` — the tokenizer test above.
- Second run on the same clean checkout (`--rerun-tasks`): `2494 tests completed, 0 failed, 7 skipped`.
- The report's "0 failed" is the **second** figure. The first measurement on the same tree was 1 failed, and it is not withdrawn:
  both stand, and the difference is the timing dependence described above.

## Not this lane: gen_palette_reach, and what is therefore not claimed

`gen_palette_reach` belongs to the **gate-fixes lane**, not to this one; this lane declines it and records the refusal here. Because
that fix has not landed, this document does **not** claim "derived tables are current" for `fc08b5d8` — `gen_keymap_defaults.py` was
regenerated and is current, and nothing is claimed about the palette-reach table.

## Which session ran this merge, and a warning about the composer

This merge was assembled by the **features-lane session `session-b821b8d7-05d4-4f95-a67e-c99341225096`** (the DSH session that
holds `/root/wt-features-next` on `features/next`).

**The DSH composer keeps one shared draft across sessions**, so a message typed for one session can land in another as a fragment.
Four supervisor messages reached this session that way — the merge rules arrived as three fragments and one complete instruction,
and one arrived after the merge had already been pushed. The next merge should be typed into the session that owns the worktree, and
the person running it should check that the whole instruction arrived before acting on it.

## Two gate-reader findings on `fc08b5d8`, classified

### (1) `edit.clearCursors` — **declaration question, declaration stays**

`tools/qa/palette_reach_unreachable.txt:4` declares it unreachable, with its reason: "answered by Escape while multi-caret is
active (multiKey), and multi-caret is not on main; it gets a palette entry when the feature lands, not before".

Checked at `fc08b5d8`: the only occurrence of `edit.clearCursors` in the app sources is the **router id** at
`app/src/main/kotlin/app/keyport/ide/MainActivity.kt:1196` — `"edit.clearCursors" to { (editor as? KpEditor)?.clearExtras() }`.
There is **no `Cmd(...)` palette row** for it anywhere in the tree. So the report that "the palette does have an entry" mistook the
bindable id in the router map for a palette row; the declaration is accurate and is not stale. **Line: `palette_reach_unreachable.txt:4`.
Nothing to delete, nothing to add.** (The row itself is a product decision for a later round, not a gate fix.)

### (2) `remote.replaceInFiles` — **reader question, not a product question; the row is correct**

The palette row exists and is legal Kotlin at `app/src/main/kotlin/app/keyport/ide/MainActivity.kt:1005`:

```kotlin
Cmd("Remote: Replace in Files (server folder)", id = "remote.replaceInFiles", "") { startReplace(true) },
```

It passes `id` **by name** and then `""` **positionally**, which Kotlin permits because the positional argument is in its own
position (the third parameter, `keys`). The declaration file has no entry for `remote.replaceInFiles`, and the reader reports it as
having neither chord nor palette row — so the refusal is about **what the reader can parse**, not about the row: a `Cmd` whose
arguments mix named and positional is unreadable to it, and since the reader now refuses an unreadable `Cmd` instead of skipping it,
the row surfaces as a missing palette entry.

**Verdict: do not touch the declaration or the row.** The fix belongs to the gate-fixes lane's reader (it must parse a named
argument followed by a positional one, or say it cannot and name the line). Line to name: `MainActivity.kt:1005`.
