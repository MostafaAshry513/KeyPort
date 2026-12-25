# Landing a QA matrix patch series onto this branch

Written 2026-12-21 from a run that lost two push attempts and one landing to rules that are not written
anywhere else. Each line is something that actually happened, not a precaution.

## The sequence that works

1. `git apply --exclude=tools/qa/ROW_INDEX.md -3 <patch>`. ROW_INDEX.md is generated; taking the patch's copy
   only creates a conflict with the tree you actually have.
2. The one conflict you will see is the generated sentence inside `<!-- BEGIN ROW COUNTS -->`
   ("Counted at this tree: N feature rows naming M ids..."). Take the patch side and let the regeneration
   rewrite it. Nothing hand-written is ever resolved by hand.
3. `bash tools/qa/derived_tables.sh --stage`. This regenerates ROW_INDEX, the counts line and the doc
   coordinate blocks. If it fails, the failure is almost always a generator underneath it, not the patch:
   run `python3 tools/qa/matrix_counts.py --emit` on its own and read what it refuses.
4. Commit with `--author="Mostafa Ashry <MostafaAshry513@users.noreply.github.com>"`, and if the patch
   edits a lib file or a gate member's script, the message carries `moves N gate entries`.

## Pairs that must land as ONE commit

- A cell patch and the amendment that stops it claiming another row's ids (F16 + the F15-snippet amendment,
  2026-12-21). Between them the tree carries a criterion-level conflict, the generator refuses on that state,
  and there is no commit you can make in the middle that has green tables.
- Same rule for any patch whose own text says "land with or after X": if X leaves the generator unable to run,
  the pair is one commit.

## A tables commit cannot be rebased through a series, only regenerated at the tip

Measured on 2026-12-25 with the references series (seven commits on 4854dd38): `git am --3way` applied the first four and
then failed at 0005, the commit that carried the regenerated tables. The hunks were not wrong - they had been generated at
the FINAL tree, where the rows below them had moved, so they could not apply to the intermediate tree the series builds on
the way there. Nothing in the failure says that; it reads like a conflict in generated content, which is the shape this
file already warns about at the top.

The rule that follows, and it is cheaper than the diagnosis: KEEP THE GENERATED TABLES OUT OF EVERY COMMIT IN A SERIES
EXCEPT ONE AT THE TIP, and regenerate there. A series that moves row coordinates in commit 3 and lands its tables in
commit 3 cannot be applied by anyone else; the same series with its tables in one final commit applies with `git am` and
regenerates once.

Two details that cost a round each:
- Taking a patch's ROW_INDEX/FEATURE_COVERAGE/GATE/QA_MATRIX counts from an earlier tip is not a fix: those files were
  generated for that tree's coordinates, and `derived_tables.sh --check` names them stale on the new one.
- When `derived_tables.sh --stage` refuses, read the generator it names rather than the table. On 4854dd38 it refused
  because `matrix_counts.py --emit` would not bless three ids another lane had added to `folder_open_rows.sh` without
  naming them in a feature row - the table was the messenger.

## QA_MATRIX.md is half hand-written: keep the counts, re-apply the clauses

Measured on 2026-12-25, and it is the reverse of the rule above. Taking the head's copy of QA_MATRIX.md to avoid a conflict
in the generated counts block also takes the head's CHECKS CELLS - and those are hand-written. A series that does it drops
another lane's clause while keeping its ids, and `matrix_counts.py --emit` then refuses with "folder_open_rows.sh:
unlisted 0 -> 3", which reads like a defect in the other lane's rows.

So: take the head's COUNTS BLOCK, and re-apply every clause your patch adds to a Checks cell. The file is not one artefact.
A quick test before you regenerate: grep for an id another lane added recently and it should be in your tree; if it is not,
you took the head's copy wholesale.

## Cherry-picking

- From a LOCAL commit, `--author` is required: the original author is preserved and the push refuses.
- From a fetched bundle ref, `--author` is still the safe call.
- A `--message` rewrite of an existing commit does not touch the tree: format-patch, `git am` with the right
  committer env, or `filter-branch --msg-filter`.

## The push, and the three things that refuse it

- `tools/qa/push.sh <url> <branch>` is the only push path. It runs the offline pass, which is resumable across
  calls that get cut at the wall; a cut pass prints INCOMPLETE and nothing failed.
- A PLAIN `python3 tools/qa/prepush.py` IS THAT SAME PASS, and it is resumable too. Every mode that runs subjects
  (plain, `--summary`, `--push`, `--from`) installs the wall handler and records each subject it proves green in
  `~/.cache/keyport-prepush-record.json`, keyed to this exact tree and this exact pass; the next call skips those and
  continues. Until 2026-12-21 the handler was installed only in the `--summary` branch and the plain pass ran
  `host_all.main([])` in one call with no per-subject record, so a plain pass killed at the wall left nothing and two
  full passes were lost to it. If a pass is cut, run it again - do not start a fresh one and do not switch modes.
- THE CARRIED-REDS BLOCK MUST SIT ON THE **HEAD** COMMIT. `prepush.py` reads `head_message()` only. Adding it
  to an earlier commit in the range looks right and refuses exactly as if it were missing.
- The block has to contain each carried subject's NAME and its reason TOKEN verbatim (`now claimed`,
  `names no cause token`, `NEW      keycode_check.py`). A subject that fails with a different token is a new
  failure wearing an old name and blocks.
- `moves N gate entries` is required per commit for a lib file or a gate member's script, and prepush says the
  number it computed, so quote it rather than guessing.

## When a generator refuses

`matrix_counts --emit` refuses to bless an id no feature row names. That is the instrument working: it is the
same trap that stopped F11's conversion. Do not pass `--accept-unlisted` to get past it - ask for a clause in
the row that should own the id. On 2026-12-21 one unowned id (MD-TASK-OPEN, from a row bundle) blocked every
patch in a twenty-three patch series at the same line.

## When a patch's base blobs are not in the repo

`git apply -3` cannot three-way a patch whose base blobs this clone does not have, and it says so
("repository lacks the necessary blob to perform 3-way merge") before falling back to a plain apply
whose context no longer matches. A queue cut against an older tree looks exactly like this, and it is
the case that cost 2026-12-21 the most time: fifteen patches were cut on a tree that is not in the
branch's history (their context carries the old F10 row, the pre-amendment F16 row, and rows that
a5769053 and 78cc82c1 renamed).

The correct response is to re-cut the patch on the tip, not to hand-resolve a cell. Hand-resolving a
cell is how a row ends up claiming what a later commit deliberately removed - the F01 title is the
worked example: the patch wanted "F01 editor, tabs, SAF open/save", and a5769053 had already taken
"SAF open/save" and "open via picker" out because the rows do not assert them.

What does work, and what was used here, is a block-replacement applier: for each hunk, find the exact
block of lines the patch removes and replace it with the lines it adds; when the whole hunk does not
match because only its context has drifted, apply the hunk change-region by change-region; skip a
region only when every line it removes belongs to a generated block (the ROW COUNTS sentence and its
per-row bullets), because the generator rewrites those. A region that is not found and is not
generated is a refusal, never a skip - and `apply_patch.sh`'s coarse fallback is worse than a refusal,
because it silently drops a hand-written hunk for a generated file (it dropped the UX2 checks cell
from the UX1/UX2 promotion on 2026-12-21).

## A patch may need a declaration written at landing

`row_cells_check.py` arrived with a self-test and no line in `tools/qa/helper_targets.py`, which the
landing guard refuses: a new subject declares the helper its self-test leans on, or the operator
cannot know what to break. Writing that declaration at landing is legitimate only when the count is
derived from the thing being declared - here `('check', 4)`, four calls counted from the check()
calls its own self_test makes - and the commit message says the declaration was added and why.

## A row script and ROW_INDEX land in ONE commit

ROW_INDEX.md carries each row's line number, so a commit that adds, removes or moves rows in a script
makes the committed index stale. On 2026-12-21 a fix to `lsp_typedef_rows.sh` landed without it and
`ROW_INDEX is fresh` plus `doc and row check` were red on main for four minutes, until the next commit
regenerated the file. Regenerate in the same commit:

    python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index tools/qa/ROW_INDEX.md

## A dispatch takes the full 40-character sha

`build_guard.py` compares the commit a build was made from with the commit the gate says it runs, as
two strings. A dispatch that names `product_sha` as an abbreviation (`d9571848b`) is refused with
"this gate runs d9571848b: a results file whose build does not match is not evidence" - before any
emulator starts, so the rows job is skipped and the merge job then refuses the partial suite. Run
50759791898, 2026-12-21, measured nothing and took six minutes to say so.

The short form belongs in a report, never in an input:

    product_sha: d9571848b239e09dfa6fc63d17a2951e4bba9f07

The guard stays strict on purpose: a prefix rule is one more thing that has to be right before a result
can be trusted, and a wrong match is worse than a refusal.

## A clause may not spell a verdict word

Writing NO-SIGNAL (or PASS/FAIL) inside a clause's prose makes `doc_citations` read it as a row id no
script emits, and `derived_tables` then refuses every table until the sentence is reworded. A clause that
talks about a verdict says "the row reports no signal" or names the id in brackets instead. Hit by dev D's
MD-SNIPPET-FIXTURE clause, 2026-12-21.

## A patch regenerated into the file it patches writes a hunk against itself

`git diff > tools/qa/mutations/logtag-off.patch` truncates the target before `git diff` reads the tree, so the diff
contains a hunk for the patch file being emptied and `git apply --check` then refuses it. Write to `/tmp` and `cp`:
`git diff > /tmp/x.patch && cp /tmp/x.patch tools/qa/mutations/...`. Hit twice on 2026-12-22, and the first time it cost
a whole prepush pass before the reason was read.

## After a scripted substitution, grep the result for the text you replaced

A `sed`/`python` rewrite over a tree is a textual edit, not a semantic one: on 2026-12-22 a substitution meant to
parameterise a server account also rewrote the word inside a comment, and on 2026-12-22/23 three of QA's replacements
changed something they did not intend. `grep -rn '<old text>'` on the applied tree and reading every match is the check;
a match in a comment or a literal string is a question for whoever owns the patch, not a local fix.

## A self-test whose fixture carries an absolute date reds on a Tuesday

A check that computes a rule against today, tested with a fixture that names a fixed day, passes on the day it is written
and fails later with nothing wrong with the tree: on 2026-12-23 `window_lint`'s ratchet cases asked a fixture holding 0
copies for "-8 or below" and three of its own cases failed, and `plain_copies_check`'s green cases had the same shape one
layer down. The check to write into a new self-test: it states the day it judges from, and its fixture's start is relative
to the day the test runs.

## A do-not-touch list that no longer matches a decision is worse than no list

The lanes keep their restricted files in the briefing each one is given, and a briefing is not a record anyone else can
read: the restriction outlives the reason, and the next lane refuses a file on grounds that stopped being true. On
2026-12-25 `lsp_rename_cross_rows.sh` was on QA's do-not-touch list while main was asking QA to convert it - the file had
carried its own copy of the folder-picker sequence and no lane record named an owner, and the box measured the leg
abstaining for exactly that reason.

The decision, recorded here so the next reader has it: `lsp_rename_cross_rows.sh` moved to QA on 2026-12-25, decided by
main, on the evidence that the leg carried its own picker sequence and no lane record named an owner. The restriction it
lifted is not recorded anywhere this lane can read, and that is said rather than invented - if the reason was real, it is
lost, which is the argument for writing the next one down here instead of in a briefing.

The rule: when a file moves between lanes, the commit that does the work says who decided and why, and this section gets a
line the same day. A list that only lives in somebody's instructions cannot be corrected by the person who finds it wrong.

And the general form, because it is the part that outlives this one file: a restriction should name who decided it, when,
and what would lift it. A restriction with no lifting condition is a rule that outlives its reason, and the next person to
meet it cannot tell whether it still applies. These three legs were almost certainly restricted for a moment rather than
as a policy - another lane was editing them at the time - and a lifting condition of "when that edit lands" would have
released them the same week instead of holding a lane off a file for a month.

## A row that runs but is in no gate entry is a red nobody is watching

Measured on 2026-12-25: `f19_pair_rows.sh` and `run_f01_f22.sh` are dispatched by five workflows - qa-multi, qa-rows,
qa-split, qa-emulator and the full gate - and neither is in `gate_entry.json`. A red in one of them is not an entry the
fleet reads and not a row nobody runs: it is a job that fails where nothing is looking, which is worse than either,
because the dispatch makes it look like coverage. The same question asked of a check that lives only in a workflow gives
the same answer, and both are worth asking whenever a row's red would be news: who reads this when it fails?

The rule: a row that can go red should be reachable by something that watches it - an entry, or a job whose failure is
reported as one - and a row that is neither should say so where it is dispatched, rather than borrowing the look of a
gate.
