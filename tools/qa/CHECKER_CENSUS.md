# The checker census

**53 checkers under `tools/qa` compile a pattern and judge the tree with it.** This is what they were measured against,
what the measurement found, and the rule that came out of it. Written 2026-12-20, after five of the first nine turned out
to be blind in the same way; re-measured 2026-12-21 on `7824a3d2`, the head of `qa/land-keyboard-flow`, which is where the work is.

The population, stated so the count can be checked rather than believed:
`git grep -l 're\.compile' 7824a3d2 -- 'tools/qa/*.py'` - every Python file under `tools/qa`, subdirectories included,
that compiles a pattern. It is 53 at `7824a3d2` and 54 at `035ebe10`, and the difference is one file:
`tools/qa/_hmut_fixture_lint.py`, the stale tracked copy of `fixture_lint.py` that the harness fix deleted. A count whose
population is a glob is only honest while the glob is written down beside it.

## The rule

**A checker finds its population, prints its count with it, and names its exclusions with a number and a reason.**

The population is what the checker claims to guard, found by the checker itself rather than handed to it in a list. The
count goes in the output every run, so `0 findings` can never stand in for `0 of 0`. An exclusion - a call site it cannot
read, a file whose emitter is resolved at run time, a row whose id is a variable - is printed with its line and a reason,
not skipped.

Three questions sort a checker, and they came from one that already passed all three (`row_population_check.py`, whose
self-test case is literally "a call site with a non-literal id is reported, not skipped"):

1. Does it find its population, or is it handed one?
2. Does it report what it could not read, with a line number, or does it skip it?
3. Does it print its count with its population?

## A reader's name is not free, and the collision is silent

**A function added to a reader must not take the name of anything that already answers a question in the same file.** The
rule is not "pick a distinct name". It is that a name in a file is a question the file can be asked, and a second
definition answers it in the wrong place, silently, while every check still passes.

The instance, on 2026-12-21, in `row_population_check.py`. A new shared reader for the ledger's data rows was first named
`ledger_data_rows`. That name already belonged to the counter further down the same file that answers "did this ledger
hold any row at all", and `check_index` asks it as `if missing and ledger_data_rows(results) == 0:`. The later definition
wins in Python exactly as it does in bash, so the call would have compared a GENERATOR to zero - always False - and the
empty-ledger finding would have gone quiet. That finding exists because a leg with a header and no rows once read green
over nothing: run 50792902840's family is the reason it is there. Nothing would have failed. The self-test cases that
prove the finding reds would have kept passing, because the mutation harness mutates the comparison and not the name.

What the person writing the reader can do, in the order that costs least:

1. `grep -n 'def NAME\|NAME(' file.py` before defining it, and read what comes back. A function that answers a question
   in this file owns its name even when it is 300 lines below the new code.
2. Prefer a name that says which question it answers, not which data it walks: `ledger_rows` reads a file, `ledger_data_rows`
   answers whether the file held anything, and only one of those is a reader.
3. Where a reader is genuinely shared by two callers, say so in its docstring and name both callers, so the next person
   looking for a helper to reuse finds that one rather than growing a second.

`dupdef_check.py` does not cover this: it reads function definitions in `tools/qa/lib/*.inc.sh` and says so in its own
WHAT THIS IS NOT. A duplicate name inside one Python file is outside every check on the tree today.

## The conclusion

**Every blind checker in this census parses SHELL CALLS. Every checker that reads dumps, evidence or documents finds its
population and prints its count.**

That is not luck. The call-form checkers each grew a private regex, anchored on the shape of the call they were written
against; the dump readers share one text reader (`lib/text_attrs.inc.sh`), and the evidence readers were written after the
lesson. The next person writing a checker should expect the defect to be in the reading of a call, not in the reading of an
artifact.

Re-measured on `7824a3d2` (2026-12-21): the population is still 53, and **no checker has been added since the first
pass**, so nothing new has gone in blind. The five blinds are the same five. What did change is which of their fixes are
on the branch: `anr_reader_check` and `lib_closure_check` are fixed there, and `single_line_count_check`'s widening sat
outside it until this page's bundle carried it in.

The other 14 files under `tools/qa` are tools rather than standing checks - four need arguments, two need a run's
artifacts, the rest print counts and have failing self-tests - and none of them reads a shell call, which is why none is
in the table above.

## The ref this page describes

The work is on `qa/land-keyboard-flow`, not on main: main is fast-forwarded from it, so a page measured on main describes
a tree nobody is working on. This one is measured on **`7824a3d2`**, seventeen commits ahead of `af6769cb`.

Three arrivals were named as landed since the first pass. Two of them are **in the fix owner's queue, not on the
branch**, which is a different state and this page says so rather than calling them missing:

- **the quote-state machine in `lib_closure`**: landed as `d9e94c1b`, and it lives inside `lib_closure_check.py` rather
  than in a separate module. Measured: `55 finding(s), 6 new`, the 8 false findings gone.
- **dev D's MD-TASK-OPEN row**: queued, not at `7824a3d2`. `tools/qa/md_task_rows.sh` there carries `MD-TASK-FIXTURE`,
  `MD-TASK-BOX` and `MD-TASK-NEST`, and the string `TASK-OPEN` appears nowhere in the tree or in `QA_MATRIX.md`. When
  the row lands, its id joins the population `doc_rows_check` reads, and that is the number to re-measure.
- **the clause-only check**: queued, not at `7824a3d2`. No file under `tools/qa` matches `*clause*` in any ref and none
  was ever added in this history; the only occurrence of the phrase on the branch is a self-test case label in
  `declaration_check.py` ("a cell with clauses and no population is quiet"). It is a checker, so when it lands it joins
  the 53 and this page needs re-running: the population rule is one command, and the five blinds are five self-tests
  plus two greps.

## The five blinds

State is measured on `7824a3d2` plus the widening this page lands with. Four of the five are fixed; `ref_lint` is open.

| checker | what it could not see | state on `7824a3d2` |
| --- | --- | --- |
| `single_line_count_check` | a `grep -c` whose PATTERN contains a `\|` - the split on a pipe treated a quoted alternation as a pipeline, so the dump argument was never reached | **fixed by the commit this page lands with** (`c98ef12d`, rebased onto the branch): `shell_quotes.py` masks quoted text and comments in one pass. With it applied, `185 finding(s) across 28 file(s)` against a baseline of 179 across 30, three files red by the new sites and two now clean because their matches were comment text |
| `lib_closure_check` | a word inside a four-line double-quoted payload read as a function call (`exists` in a probe file) | fixed on the branch (`d9e94c1b`): a quote-state machine that carries across lines. `55 finding(s), 6 new`; the 8 false findings are gone. It was QA's instrument and QA fixed it |
| `anr_reader_check` | one spelling of `crashed`, so a per-sample window (`crashed "$win"`) was invisible, and so was the half that asks whether the caller sources the window | fixed on the branch (`eefe9349`): any call with an argument, a variable must be assigned, a literal is named |
| `provenance_gap_check` | a row declared after `want X &&` or in a case arm - the matcher is anchored to the start of the line | fixed: `EMITS` and `EMITS_ROW` read a command position (the line, or after `&&` `\|\|` `;` `{` `(` `then` `do`, or a case arm's `)`), comments and quoted payloads are stripped before the match, and a call that is a function body on its own line is not a call. The population went from 40 to 43: `anr_stall_cell.sh` (a `*)` arm), `qa_guest2.sh` and `qa_release.sh` (both write every row through their own `r()`), and the three shapes it must NOT read - `proof.inc.sh`'s documented comment, `doc_rows_check_selftest.sh`'s printed fixture, `verdict_selftest.sh`'s `t_pass() { res ... }` - are self-test cases |
| `ref_lint` | a row whose id or text is a variable, so those rows' verdicts are never read for a deferral | open, and currently harmless: it reads 1326 rows in 163 scripts and reports 0 deferrals, because the variables resolve rather than hide a deferral |

Two of the five share one cause: a regex that does not know what a quoted string is. `lib_closure_check` now carries a
quote-state machine (`unquoted(line, stack)`) whose state survives the line break, because a four-line payload and an
apostrophe in a comment are the two shapes a per-line reader gets wrong in opposite directions. `single_line_count_check`
still splits a pattern on a pipe, which is the same blindness on the other axis: the text inside quotes is read as shell
syntax. Its repair is `c98ef12d`, and that is the one still sitting outside the branch.

## The models

These pass all three questions and are the standard the rest are measured against: `row_population_check`,
`emitter_args_check` (`1472 call site(s) over 93 script(s)`, plus `37 call site(s) in 5 file(s) unjudged - their emitter is
supplied at run time`), `needle_witness_check` (grades its own ignorance: RED where an artifact is held, DEBT where none
is), `evidence_product_name_lint` (`3 latent on an emitter that runs no evidence check`), `window_lint`, `fixture_lint`,
`evidence_cell_lint`, `keycode_check`, `control_assert` (exits 2 rather than judging nothing).

## The switches: a declared optional read is not a silencer

Six variables in this tree exist to make a check stop working: `SABOTAGE` in five checkers, and `KP_PUSHED_RANGE` in
`entry_fields_check`. Each one is a switch whose only job is to let someone watch the check go red, so the check can be
believed when it goes green. Two files turn `SABOTAGE` on rather than read it: `host_all.py` runs the shell self-tests
with `SABOTAGE=1`, and the mutation harness's shell arm uses it as the flip.

| file | what the switch does when it is set |
| --- | --- |
| `emit_cost_check.py` | makes the compare function pass everything, so its redcheck proves the comparison can go red |
| `emitter_guard_check.py` | judges an unguarded emitter body as if the sweep had not happened |
| `lib_entries_check.py` | stops a member's own bytes from moving its entry, so its redcheck can prove that rule can go red |
| `palette_chord_check.py` | replaces the check with one that finds nothing |
| `ledger_collect.py` | turns a real collection run into a deliberate failure |
| `entry_fields_check.py` (`KP_PUSHED_RANGE`) | not a sabotage switch: the range a push is adding, which a gate run must not map or every entry is judged against a range no push produced |

Three facts about them, and the third is the one that matters:

1. Every one is compared against `'1'` inside a guard whose comment names the redcheck it exists for, so a reader can
   tell a switch from a read without running anything.
2. Every one is declared in `env_reads_check.DECLARED_OPTIONAL` with a sentence saying what setting it would do to a
   real run. The declaration is printed as a note on every run that relies on it, so it is a record, not a silencer.
3. **None is mapped in any workflow, and a workflow that mapped one is itself reported as a defect.** A mapped switch
   turns a real run into a deliberate pass, which is the silent-green shape these files exist to catch; the branch in
   `env_reads_check` that reports it was added for exactly that, and a self-test case covers it.

Measured on 2026-12-20 rather than read off the comments, so the next reader does not have to run them again:

- `SABOTAGE=1 python3 tools/qa/lib_entries_check.py --self-test` -> **3 case(s) wrong**; without it, 0.
- `SABOTAGE=1 python3 tools/qa/emitter_guard_check.py --self-test` -> `ok sabotage: an unguarded body is 1 finding(s),
  and the check must not pass it`.

And the other direction, the one that would turn a switch into a wound: a file left flipped by an interrupted mutation
run. `committed_mutation_check.py` reports "no declared helper target carries a single-operator flip" on this tree, and
the mutation harness names a leftover by name before it measures anything. So a switch that is set on purpose is a
fixture, a switch left set in a file is a wound, and the tree carries a check for the second one.

## What the measurement turned up besides blindness

- `tools/qa/_hmut_fixture_lint.py` was a tracked copy of `fixture_lint.py` at an older revision, left behind by a run of
  the mutation harness that wrote its scratch copy into the tree. It reported **408 findings** and failed its own
  self-test twice, so any glob-driven run of "all checks" saw 408 phantom findings. Deleted before `7824a3d2`.
- Before the widening, `single_line_count_check` read 179 findings across 30 files at `7824a3d2` and its baseline
  agreed exactly. That is what
  a blind checker with a matching baseline looks like: the agreement is not evidence, because the reader cannot see the
  part of the population it splits wrong. Its baseline also carried comment text as defects - 3 of the 186 entries - so
  the number it agreed with had never been counted from the tree alone.
- `doc_rows_check` reads declared ids from one of three grammars a row can declare in, and 885 distinct literal ids are
  passed to `res`/`resm`/`resn` across the tree. Every consumer of that population multiplies whatever the reader cannot
  see; `control_legs_check` already inherits it. The fix is not a fourth grammar, it is one form and the others made
  impossible.

## Reachability: which checkers a push can stop

**A checker that runs nowhere a push can be stopped by it is not a check on a landing, however well it is wired.** The
census above counts checkers and judges their readers. This section counts where they RUN, because the two questions have
different answers and the second one is the one a landing depends on.

**Measured 2026-12-29 at `d10a4dcc`, and the reader is named so the count can be checked rather than believed.**
Population: every `.sh` and `.py` under `tools/qa`, 373 files. Roots, in two classes:

- **A root a push to main can reach.** `.github/workflows/build.yml`, `identity-on-push.yml` and `qa-host.yml` each
  declare a `push:` trigger whose branch filter includes `main` (read from the `on:` block itself, not from a summary),
  and the local push path `tools/qa/push.sh` plus `.githooks/pre-push` and `tools/qa/hooks/pre-push` runs before any
  push leaves.
- **A root only a deliberate run reaches.** The nineteen `workflow_dispatch`-only workflows, `qa-full-gate.yml` among
  them, and the two that trigger on a push to `kp-qa` alone with a narrow path filter (`qa-gate.yml`, `qa-maestro.yml`).

From a root the reader follows a script's name into any `tools/qa` file that is itself reached, transitively, matching
the name with and without its `.sh`/`.py`. It reports:

| where it runs | files |
| --- | --- |
| a root a push to main can reach | 347 |
| only a root a deliberate run reaches | 17 |
| nothing reaches it | 9 |

**The 347 over-states and the 9 under-states, and both directions are the reader's, not the tree's.** A name mentioned
anywhere in a reached file, in a comment as much as in a command, counts as reachability, so a script nothing runs can
be counted as reachable. A script whose name is built at run time from a variable cannot be seen at all, so a script
something does run can be counted as unreached. The two numbers are a ceiling and a floor; neither is a verdict.

**The 17 are all device row scripts, and that is the structural fact this section exists to record.** `build.yml` builds
the APK and runs no rows; the workflow that runs device rows, `qa-full-gate.yml`, triggers on `workflow_dispatch` only.
So a landing's push proves the app compiles and proves nothing about a row, and the wiring of a row script decides how it
runs when somebody dispatches - never whether a push can be stopped by it. `close_tabs_rows.sh`,
`f06b_term_font_rows.sh`, `files_tree_arrives_rows.sh`, `md_linkcheck_rows.sh`, `md_rename_rows.sh`, `md_toc_rows.sh`,
`parse_notice_rows.sh`, `picker_initial_uri_probe.sh`, `python_tools_rows.sh`, `r11a_partial_rows.sh`, `reopen_rows.sh`,
`revert_rows.sh`, `save_all_rows.sh`, `symbol_rows.sh`, `term_notice_ungranted.sh`, `terminal_exec_probe.sh`,
`terminal_switch_control.sh`.

**THE 17 ARE NOT A WIRING BACKLOG, AND THIS IS THE SENTENCE THAT SHOULD STOP SOMEONE SPENDING A NIGHT ON THEM.** Device
rows cannot stop a push at all - not because they are unwired, but because the only workflow that runs them is
`workflow_dispatch`-only and an emulator run cannot sit in front of a push. Wiring one of them into a push-triggered
workflow would not make it able to refuse a landing; it would only make the push wait for an emulator. Their wiring
decides how they run when somebody dispatches, and that is the whole of what it decides.

**So the push gate is the host-side checks, and those are the ones worth getting right.** Of the nine, two read the tree,
answer a question, and need no device, argument or ledger - so they are now steps in the push-triggered host job:
`wiring_tests.py` ("every sourced file a script names exists") and `row_ids_dynamic.py` ("a row id is a name, not an
English word in the id position"). Each is its own step entry, not one joined body, so the runner's table names which one
failed. The other seven stay where they are, each with its reason: `arabic_ime_probe.sh` and `ime_dbg.sh` need a device;
`patch_discrimination.sh` takes `--patch N`, so it is a tool and not a check; `ledger_count_compare.py` needs a ledger a
run writes, and the run writes none at the path it reads - that is the same gap as the per-job run duration, a tool that
reads something the run does not write, and it is noted against that item; `bare_evidence.py` and `pre_push.sh` are
reporters, and `composed_pass.py` is the composed pass itself, 62 seconds over the readers on a clean tree with rc=0 -
long, not hung, and it belongs in a deliberate run rather than in front of a push.

**The 9, and what running each one by hand says about it:** `wiring_tests.py` rc=0, `row_ids_dynamic.py` rc=0,
`bare_evidence.py` rc=0, `arabic_ime_probe.sh` rc=0 on a device-less host with "latin nodes: 0 arabic nodes: 0" (its
subject is a device, so that rc is not a verdict), `pre_push.sh` rc=0 and silent; `ime_dbg.sh` rc=2 with a NO-SIGNAL row
naming the missing device, `ledger_count_compare.py` rc=1 for a ledger that is not there, `patch_discrimination.sh` rc=2
asking for `--patch N` (a tool, not a check), `composed_pass.py` killed at 20 seconds with no output. None of the nine is
named by a push-triggered root, so none of them executes in a push - which is the whole finding.

**WHY THE EARLIER COUNT SAID 18 AND NOT 9.** A previous reader reported "18 run nowhere" out of a 220-file population. It
looked for a script's name in a workflow `run:` line and did not read a Python list, so every script a registry names -
`host_all.py`'s device-free self-test step is the largest of them - read as unreached. That is the same defect this
census's own first sections are about, in the same direction: a reader that parses one form and reports the others as
absent. The instance is `source_path`'s `$HERE`, `wf_lint`'s comment, and `gen_palette_reach`'s named arguments. A count
of "runs nowhere" is only worth its reader, which is why both readers are named here and neither number is quoted alone.

## Judged on a push: four groups, not three

**"Runs only as `--self-test`" is two different defects, and most of the host-side list is not a wiring gap at all.** The
distinction that decides where a checker's home is: does its bare run JUDGE THE TREE, or does it need an artifact only a run
produces? Measured 2026-12-29 with `python3 tools/qa/wf_lint.py --unjudged` (48 checkers no push-triggered job judges, of
223 in the population), and then by running each host-side one bare:

- **Judges the tree bare, needs one entry.** `generator_selfread_check.py` was the first: it ran on every push as
  `--self-test` and judged nothing, and its bare run answers the tree's question ("0 problem(s), 6 note(s)"). Wired, and
  its baseline line deleted.
- **Judges the tree bare and is RED today.** `env_reads_check.py` ("24 workflow(s) read, 4 defect(s)"), `palcmd_check.py`,
  `read_swallow_check.py` ("69 new, 0 stale"), `prepush.py`. These are not wiring gaps: wiring them turns the push red on a
  finding nobody has read, so the finding comes first and the entry follows it.
- **Needs a device run's ledger, so its home is the job that writes one.** `allowance_check.py` (`--script`/`--results`),
  `row_evidence_sweep.py` (`--results`/`--out`), `row_dup_check.py` (a `results.md`), `row_ids_check.py`, `row_gate.py`,
  `control_assert.py`, `anr_keyline.py`, `anr_window.py`, `anr_stallwatch.py`, `anr_trace_read.py`, `aggregate_counts.py`,
  `cold_start_split.py`, `gate_entry_block.py`, `evidence_token_check.py`, `mutation_provenance.py`, `patch_base_check.py`,
  `run_commit.py`, `run_timings.py`, `unit_test_rule_leg.py`, `ledger_collect.py`, `ledger_from_artifacts.py`,
  `ledger_heartbeat.py`, `hotenc_bytes.py`, `build_guard.py`, `frame_diff.py`, `layout_check.py`. Twenty-seven of the
  thirty-six. Their reason is the device rows' reason with a different subject, and naming them "not push-judged" is the
  honest answer rather than a backlog.
- **Not a checker at all.** `lib_src_lines.py` is a library two checkers import; its bare run is its own self-test.

**AN EARLIER GENERALISATION WAS WRONG, AND IT IS RECORDED HERE SO THE NEXT READER DOES NOT REPEAT IT.** Having wired
`generator_selfread_check.py`, this lane reported that "the rest judge the tree bare and each needs one entry". They do not:
twenty-seven of the thirty-six need a device run's ledger. The generalisation came from one case and was corrected by
running all thirty-six bare, which is the same lesson as the rest of this file - measure the population, do not infer it
from the member you happened to look at.

**The rule that comes out of it: a checker whose subject is a run's artifact is judged by the job that writes the artifact.**
A push has no ledger, no dump and no logcat, so "no push-triggered job judges it" says nothing about such a checker - and
counting all 48 as one debt is how a third of them looked fixable where they are.

**TWO THINGS THE LAST TWO READINGS LEFT THAT ARE ITEMS, NOT MEMORY.** Both are the same class as the rest of this file:
a check that cannot refuse, and a row that cannot hold its answer.

- **A self-test that cannot be made to fail is a test that cannot refuse.** `prepush.py`'s red on 9359d143 is
  `mutation harness: 1 subject(s), 0 flipped, 1 could not be made to fail: row_gate_wiring_check.py (baseline)`. The
  subject is a self-test, the mutation harness could not produce a change it rejects, and a self-test in that state
  passes whatever the tree does. Its baseline is where that gets judged, and until it is, `row_gate_wiring_check.py`'s
  green is not evidence.
- **A fixture that picks its target by 0 points will pick a different one when anything else moves.** `palcmd_check.py`
  reports `qa_features.sh:220` typing "toggle auto save" and landing on the after-a-delay entry by 0 points over the
  on-focus-loss one. A margin of zero is not a passing row; it is a row whose verdict is decided by whichever ranking
  tweak comes next. It needs a declared target, like the seven rows missing one.
