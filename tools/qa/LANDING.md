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

## Cherry-picking

- From a LOCAL commit, `--author` is required: the original author is preserved and the push refuses.
- From a fetched bundle ref, `--author` is still the safe call.
- A `--message` rewrite of an existing commit does not touch the tree: format-patch, `git am` with the right
  committer env, or `filter-branch --msg-filter`.

## The push, and the three things that refuse it

- `tools/qa/push.sh <url> <branch>` is the only push path. It runs the offline pass, which is resumable across
  calls that get cut at the wall; a cut pass prints INCOMPLETE and nothing failed.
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
