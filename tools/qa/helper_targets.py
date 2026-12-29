#!/usr/bin/env python3
"""What each self-test's helper is, declared before the operator may break it.

WHY A DECLARATION AND NOT AN INFERENCE
  The per-case rule proves that each of a subject's CASES can fail. It does not prove the fixture is looking at the thing
  it claims: a fixture can flip its own expectation and red while the helper it is supposed to exercise is never entered.
  The second operator breaks the HELPER and requires the subject to red - and it cannot infer which helper that is. A guess
  there mutates the wrong function, the subject stays green, and the operator becomes the ceremony it exists to prevent.

  So every subject declares its target here: the file, the function or block, and what breaking it means. The operator
  refuses to run a subject that has not declared one and reports it as a finding, which is the same rule that keeps a new
  harness from joining untested.

HOW THE PYTHON ENTRIES WERE CHOSEN, and what that costs
  The helper the subject's self_test calls MOST, with the call count recorded beside it. That is mechanical and it is not
  the same as "the most important thing in the file": a subject whose most-called helper is trivial will report that
  breaking it does not red it, and that is a finding about the fixture rather than about the helper.

  THE NUMBER IS CALLS MADE BY THE SELF_TEST, counted by wrapping the helper and running the subject's self_test, and not
  call sites of the helper in the file. A call-site count is the wrong measure for the purpose: the helper a subject leans
  on hardest usually sits in one check() and is entered once per fixture, so generator_selfread_check.py has ONE `probe(`
  site and TEN calls - a site count cannot tell that apart from a fixture that touches the helper once. Measured this way
  on 2026-12-16: control_assert 14, evidence_token_check 12, allowance_check 16, aggregate_counts 10,
  generator_selfread_check 10. The number is a comment that nothing reds on (mutation_harness reads the function name and
  never this field), so it is recorded with its measurement and its method rather than left as a remembered figure.

THE SHELL ENTRIES are the ones that source a subject from the tree. The other eighteen build their subject by extracting a
block out of a bigger file or by driving a fake tool, and each needs its declaration written by hand. They are absent from
this table on purpose: an absent declaration is a finding, not a pass.

USAGE  read by mutation_harness.py --helper
"""
# THE SHAPE BEHIND FOUR OF TODAY'S FAILURES, AND IT IS ONE SHAPE: AN INSTRUMENT THAT REPORTS ON A TREE IT DID NOT
# MEASURE. Each instance looked like a different bug and each cost a cycle:
#   - a regex over shell reported 175 findings in a tree with one, because it was not a parse of the shell (this file,
#     below);
#   - a self-test read GITHUB_EVENT_PATH and answered about the real event rather than its fixture;
#   - a check measured a worktree that was not the commit anyone thought, because `git worktree add` said nothing and left
#     an older checkout;
#   - a self-test annotated the run with ::error for its own fixtures, so a green check put three stale-baseline entries
#     on a tree that had none.
# The general rule, and it is cheap to apply: WHEN A CHECK BOTH SELF-TESTS AND REPORTS, THE TWO STREAMS MUST BE SEPARATE,
# and a check that reads the environment must be able to say which tree it read. A green result and a result that never
# looked are indistinguishable until one is made to fail on purpose - so make one fail, and make the instrument print
# what it measured rather than inferring it from the outcome.
#
# A REGEX OVER SHELL IS NOT A PARSE OF SHELL, AND THIS FILE IS WHERE THE COST OF FORGETTING IT WAS PAID. On 21 Dec a
# sweep for one shape - a lib function that sets a reason variable, called by a caller that captures stdout in a
# subshell, so the reason is thrown away and the row reports a cause it never read - produced 22 candidates and then 175,
# and BOTH SETS WERE ENTIRELY FALSE. The first split function bodies on the next `^name() {` and so attributed every
# variable to the wrong function; the second matched `||` as a pipeline. Attributed by brace-balanced body and checked
# against the readers that print the variable, the answer was ONE instance, term_run_local_rows.sh:55.
#
# The negative result belongs in the record with the positive one, so nobody redoes it: the other shape - a lib call in a
# pipeline whose reason variable is read afterwards - has NO live instance in this tree. Every hit was a `||` branch,
# where the function runs in the current shell and its variables survive. A sweep that reports 175 findings in a tree
# with one is not a sweep; it is a grep with a verdict attached, which is the same defect as a check that cannot fail,
# one level up.

TARGETS = {
    # BATCH 4, 2026-12-29. Four more the walk could only call undeclared, each named by the line that reaches the file.
    'sel_band_selftest.sh':         ('rt_mc_decide.sh', 'rt_mc_decide: the band decision and the colour it returns'),                 # line 70: cp "$HERE/rt_mc_decide.sh" "$OUT/stub/rt_mc_decide.sh"
    'term_text_selftest.sh':        ('term_text_rows.sh', 'term_text: the predicates that decide how terminal text is shown'),        # line 21: ADB=false TT_PREDICATES_ONLY=1 . "$HERE/term_text_rows.sh"
    'ux2_exits_selftest.sh':        ('ux2_exits_pred.sh', 'the exits predicate: whether a run reached its exit and what it left'),     # line 9: else . "$HERE/ux2_exits_pred.sh"; fi
    'ux2_menuscroll_selftest.sh':   ('ux2_menuscroll_pred.sh', 'the menuscroll predicate: whether the menu scrolled as asked'),        # line 9: else . "$HERE/ux2_menuscroll_pred.sh"; fi
    # BATCH 3, 2026-12-29. The python-target family. Two shapes, both already supported and neither declared: a python
    # fixture names a function in its own module plus the number of invertible comparisons there, and the harness runs the
    # fixture against a copy with one comparison inverted; a shell fixture names the .py file it drives, and the shell
    # operator flips a comparison in its text. Each was measured to red on the mutation named in the comment before it was
    # written. commit_identity_check.py carried a baseline reason saying nothing in it was invertible; line 146 reds it.
    'anr_keyline.py':               ('self_test', 2),        # self_test(): line 94 if got == want -> if got != want
    'anr_trace_read.py':            ('self_test', 14),       # self_test(): line 185 rc == 1 inverted
    'first_of_many_check.py':       ('self_test', 9),        # self_test(): line 143 b[0] == ['a.py:1'] inverted
    'commit_identity_check.py':     ('introduced_by', 5),    # introduced_by(): line 146 if code != 0 -> if code == 0
    'workflow_step_lint.py':        ('check_doc', 6),        # check_doc(): line 61 if steps is None -> if steps is not None
    'row_exit_check.py':            ('self_test', 6),        # self_test(): line 97 the row-write finding case inverted
    'doc_rows_check_selftest.sh':   ('doc_rows_check.py', 'the rows check: the row shapes it accepts and the reason it prints'),  # line 2: doc_rows_check.py
    'menubar_seen_selftest.sh':     ('menubar_seen.py', 'menubar_seen: whether a menubar was seen, and what it reports'),        # line 27: HERE/menubar_seen.py
    # BATCH 2, 2026-12-29. The family whose target path is built at runtime - `$HERE/<file>`, a conditional source, or an
    # awk extraction out of the row script - rather than a literal SRC= assignment. The file is still known statically, so
    # it can be declared; the line that names it is quoted here so the declaration can be checked without opening the
    # fixture. Each was measured to red on the mutation shown before it was written.
    'term_scroll_selftest.sh':      ('lib/term_scroll.inc.sh', 'the scroll band: the lines the window keeps and the row it scrolls to'),  # line 5: . "$(dirname "$0")/lib/term_scroll.inc.sh"
    'f13_grammar_selftest.sh':      ('f13_grammar_rows.sh', 'f13 grammar: the predicates that decide what the row prints'),          # line 15: ADB=false F13_PREDICATES_ONLY=1 . "$HERE/f13_grammar_rows.sh"
    'gate_walk_selftest.sh':        ('gate_walk.sh', 'reg_verdict(): the verdict a gate walk records for a step'),                    # line 16: awk '/^reg_verdict\(\)/...' "$HERE/gate_walk.sh"
    'gitwrap_perf_selftest.sh':     ('gitwrap_perf_pred.sh', 'the perf predicate: how long a wrapped git call is allowed to take'),    # line 13: else . "$HERE/gitwrap_perf_pred.sh"; fi
    'qatouch_nocontrol_selftest.sh': ('qatouch_pred.sh', 'the no-control predicate: whether a tap reached the app'),                  # line 16: else . "$HERE/qatouch_pred.sh"; fi
    'rt_mc_status_selftest.sh':     ('rt_mc_status_pred.sh', 'the status predicate: the carets and sel it reads off a status line'),  # line 10: else . "$HERE/rt_mc_status_pred.sh"; fi
    # BATCH 1, 2026-12-29. Six fixtures the walk could only report as "declares no target", each declared against the
    # file its own body names - the SRC= assignment or the source statement is quoted with its line number, so a reader
    # can check a declaration without opening the fixture. Every one was measured to red on a comparison inside the
    # declared target before it was written here: a declaration nobody proved is a green fixture marked proven.
    'verdict_selftest.sh':          ('run_f01_f22.sh', 'the runner: the ordered f01..f22 steps and the exit status they leave'),        # line 36: SRC=tools/qa/run_f01_f22.sh
    'row_cells_selftest.sh':        ('lib/row_cells.inc.sh', 'row_cells: the cells a row carries and the reason column it fills'),     # line 167: . "tools/qa/lib/row_cells.inc.sh"
    'table_selftest.sh':            ('../../.github/workflows/qa-full-gate.yml', 'the full gate workflow: the job graph and the steps that carry it'),  # line 28: SRC=${1:-.github/workflows/qa-full-gate.yml}
    'dump_selftest.sh':             ('lib/dump.inc.sh', 'dump: the frame capture, and the attempts and settle knobs that gate it'),     # line 19: INC=tools/qa/lib/dump.inc.sh
    'term_applets_selftest.sh':     ('lib/term_applets.inc.sh', 'the terminal applet band: which applets are shown and how they lay out'),  # line 4: . "$(dirname "$0")/lib/term_applets.inc.sh"
    'term_jobs_selftest.sh':        ('lib/term_jobs.inc.sh', 'the terminal jobs panel: the job rows and the state each carries'),      # line 4: . "$(dirname "$0")/lib/term_jobs.inc.sh"
    # ---- TEN DECLARATIONS ADDED WHEN THE WALK NAMED THEM, AND THE COUNT'S METHOD IS THE POINT ----
    # The ten below were the whole of the walk's first shard on 2026-12-29: subjects that source a helper from the tree and
    # had no declaration, which the operator reports as a finding rather than a pass. The python counts are CALLS MADE BY
    # THE SUBJECT'S self_test, measured by wrapping every module-level function and running it (the method this file's
    # header describes), not call sites.
    # exec_bit_check.py IS THE EXCEPTION AND ITS ZERO IS MEASURED TOO: its self_test runs the script as a SUBPROCESS against
    # a temporary git tree, so no in-process call count exists. findings() is the decision the fixture drives - it is what
    # turns the tracked modes into the list of non-executable scripts - so breaking it is what the walk should do.
    'exec_bit_check.py':            ('findings', 0),
    'junit_verdict.py':             ('read_results', 7),
    'mutual_recursion_check.py':    ('calls', 15),
    'palette_ids_check.py':         ('measure', 5),
    'palette_rows_check.py':        ('check', 4),
    # collect() IS WHERE THE DECISION IS, and seconds_between() was the wrong target: it computes a difference and compares
    # nothing, so the walk found no invertible comparison in it. collect() decides which jobs are written and what a missing
    # timestamp becomes, and it holds three flippable comparisons.
    'run_timings.py':               ('collect', 2),
    # scan() IS THE DECISION - it decides which call sites are guarded - and enclosing_start() was the wrong target: the walk
    # found no invertible comparison in it, which is a declaration that cannot be broken rather than a fixture that cannot fail.
    'snippet_gate_check.py':        ('scan', 5),
    # report() HOLDS THE CEILING COMPARISON, and sites() was the wrong target: the walk found no invertible comparison in it
    # ("no invertible comparison inside the declared helper sites()"), which is a declaration that cannot be broken rather
    # than a fixture that cannot fail. report() decides the red on a ceiling that rose and on a count that fell.
    'raw_dump_check.py':            ('report', 6),
    # THE TWO SHELL SUBJECTS SOURCE THEIR HELPER, so the entry names the lib and what breaking it means: fixture_push owns the
    # push and the EXIT trap that removes what it pushed - broken, the fixture is left on the device and the self-test's
    # "an early exit removes the fixture too" case reds. grant_stop is the run-level stop that counts the abstaining rows
    # and answers 2; broken, the self-test's "the sentence carries the count read off the ledger" reds.
    'download_fixture_selftest.sh': ('lib/download_fixture.inc.sh', 'fixture_push and the EXIT trap that removes what it pushed'),
    'grant_stop_selftest.sh':       ('lib/grant_stop.inc.sh', 'grant_stop: the reason, the ledger count and the answer 2'),
    # THE CALLER, NOT THE ARM IT CALLS. f06b_grid_why_selftest.sh drives grid_why_row(), which picks the arm, refuses a
    # state that names no reason, and puts the sentence where the reader sees it - grid_unmeasured() underneath it is three
    # printf arms with no comparison, so a declaration there is one that cannot act (measured: the operator found nothing
    # to flip and none of its three data mutations redded the fixture). Broken here, the refusal case and the two
    # composition cases disagree with their expectations.
    'f06b_grid_why_selftest.sh':    ('f06b_term_font_rows.sh', 'grid_why_row: which arm is chosen, the refusal when a state names no reason, and where the sentence sits in the abstention'),
    # FOUND BY THE SAME WALK ON THE NEXT SHARD, and the same rule: a subject without a declaration is a finding. This one
    # extracts the Aggregate step out of the workflow and drives it with the host job's own HOST value, so its subject is
    # the workflow file rather than a lib.
    'host_gate_selftest.sh':        ('../../.github/workflows/qa-host.yml', 'the Aggregate step: the host job HOST value turned into the run colour'),
    # chord_problems() IS THE WHOLE SUBJECT: it reads the advertised chords and the branches that claim them,
    # and both findings are one comparison inside it - `len(group) > 1` for a chord assigned twice and
    # `if not missing` for a branch that does not test a modifier the chord carries. Flipping either makes the
    # subject red on the tree, which is what the walk requires. Four call sites, all in self_test().
    'chord_check.py':               ('chord_problems', 4),
    # read_doc() HOLDS THE ONLY INVERTIBLE COMPARISON IN THIS SUBJECT. The decision table's rows are read here and the
    # reason rule is `len(reason) < MIN_REASON` - a comparison. check() is set arithmetic (`unbound - set(rows)`) and
    # chordless() is a regex harvest, so neither offers the walk anything to flip; inverting the reason rule makes the
    # self-test's short-reason case disagree with its expectation, which is the walk reaching the decision rather than a
    # line near it. Two calls, both through check() from self_test().
    'row_ids_check.py':             ('check', 5),
    'keymap_decisions_check.py':    ('read_doc', 2),
    # ---- python: the helper its self_test calls most, and how many times the self_test calls it
    # body_span() IS WHERE A CLASS'S BODY ENDS, and every fixture in this subject's self-test turns on it: the span it
    # returns is the population the member set is read from, so inverting its `depth == 0` makes a class's body end in
    # the wrong place and the self-test's cases disagree with their expectations. scan() was the first declaration and
    # the harness refused it - no invertible comparison inside it, only membership tests - which is the harness doing
    # its job rather than a reason to pick a different reading. Three calls, counted by wrapping the helper and running
    # the subject's self_test, which is the method this file's header prescribes.
    'kotlin_qualified_call_check.py': ('body_span', 3),
    # refused() IS THE REFUSAL ITSELF, ASKED OF THE GUARD. This subject's whole decision is whether a leg refuses a flag
    # where the APK belongs, and the fixture asks that by running apk_arg rather than by reading the source line - so the
    # target is the function that turns the guard's exit status into that answer, not the tree-side scanner beside it.
    # Breaking it makes every refusal case in the self-test disagree with its expectation, which is the walk reaching the
    # decision rather than the thing nearest to it. Five calls from self_test().
    'apk_guard_check.py':           ('refused', 5),
    # findings_in() IS THE WHOLE DECISION: it locates the throttle branch and reports which of its three parts is gone.
    # The anchor comparison (`i < 0`) and the post comparison (`end < 0`) are both invertible, and inverting either makes
    # the clean-source case disagree with its expectation, which is the harness reaching the decision rather than the
    # print beside it. Five calls from self_test(): the shipped source, the three removed facts, and the missing anchor.
    'throttle_source_check.py':     ('findings_in', 5),
    # judge() IS THE DECISION ITSELF. The harness enumerates SIX comparisons inside it that can be flipped: in caret-bar
    # the two early
    # exits (`c['diff'] == 0` and the control's `k['diff'] == 0`), the bar's shape (`cb[3] >= 15`, `cb[2] <= 80`), and
    # the two-bars case (`cb[2] > kb[2]`, with the control's box inside it); in repaint-text the early exit again and the
    # width rule (`cb[2] > max(80, kb[2])`). Flipping any of them makes the
    # self-test's two judging cases disagree with their expectations, which is the walk reaching the thing that decides
    # the answer rather than the print beside it. Two calls from self_test(): one caret-bar, one repaint-text.
    'frame_diff.py':                ('judge', 2),
    'aggregate_counts.py':          ('aggregate', 10),
    'arm_manifest_check.py':        ('check', 3),
    # check() is where every manifest verdict is decided - the four `bad.append` branches and the 'unused' early
    # continue - so inverting one of its comparisons makes the self-test's own manifests disagree and the subject
    # reds. Counted by call: self_test() enters it three times (two fixture manifests and the complete one).
    # A NEW HELPER ARRIVES WITHOUT A DECLARATION UNLESS THE SAME EDIT ADDS IT - three today, so the rule is written here
    # rather than remembered: if you add a checker, add its target in the same patch. run_commit.py's whole decision is
    # resolve(): (commit, exit code) for one run's answer, and the comparison is `sha != ""`. Inverted, an answer naming
    # no commit resolves to ("", 0) - the caller is told to carry on and prints an empty string that reads like a
    # commit - and the self-test's four "names no commit" cases go red. That is a real break, not a cosmetic one: it is
    # the difference between exiting 4 and writing a label for a tree nobody named. Five calls from the self-test.
    'patch_base_check.py':          ('judge_text', 9),
    'run_commit.py':                ('resolve', 5),
    # THE HEARTBEAT'S PROPERTY IS "A START WITH NO END IS A NIGHT THAT DIED", and ended() is that property in one
    # comparison. Inverted, every start counts as ended, a collection that died reads as a normal night, and the
    # self-test's case asserting the died message goes red. A target that cannot break that sentence would be the
    # defect this table exists to prevent: the file would exist and could never be shown to say anything.
    'ledger_heartbeat.py':          ('ended', 4),
    # The entry-fields check exists because a field nobody looked at reded a gate. Its target is problems_for and not
    # sources_hash: the hash helper is a pure sha256 with no comparison in it for an operator to invert, so a declaration
    # pointing at it can never be flipped and the walk reported the fixture as unable to fail. problems_for is what the
    # self_test actually leans on (seven calls) and it holds the rule under test - "the list and the hash disagree".
    'entry_fields_check.py':        ('problems_for', 7),
    # FIVE CALLS, one per self-test case: plan() holds the four refusals and the safe-merge path, so inverting any of its
    # comparisons reds at least one case. It is declared rather than baselined on the commit that adds it: a tool added
    # today is not admitted debt, and the walk found it as "1 new" when this file did not carry the line.
    'gate_entry_block.py':          ('plan', 5),
    # FIVE CALLS, one per self-test case, and the same rule as the line above: a tool added today is not admitted debt.
    # check_one is where the claim is judged - matches before the apply, survivors after it - so inverting one of its
    # comparisons reds the case that asserts a survivor is a red. The walk found this file as "1 new" when it arrived
    # without this line, which is the finding the table exists to produce.
    'mutation_coverage_check.py':   ('check_one', 5),
    # FOUR CALLS, one per self-test case, and the same rule again: a tool added today is not admitted debt. problems()
    # holds the only comparison the verdict turns on - whether the evidence string is in the tree - so inverting it
    # reds both directions at once. The walk found this file as "1 new" when it arrived without this line.
    'measurement_queue_check.py':   ('problems', 4),
    # THE COMPARISON IS IN newest(), NOT IN render(). render() interpolates three values and compares nothing, so a
    # declaration pointing at it gave the operator nothing to invert - the walk said so in those words. newest() holds
    # the only comparison in the file, `str(rec.get('ts') or '') > ts`, which is the rule the whole page exists for: a
    # hand-written "newest record" line goes stale in the direction that matters. Inverting it reds the arm that
    # asserts the page names the newest record the ledger holds.
    'ledger_readme.py':             ('newest', 5),
    # THE THREE CHECKERS THAT COULD NOT BE FLIPPED UNTIL THEY HAD A HELPER TO FLIP. Each decided its verdict inside
    # run() or main() with no invertible comparison anywhere a declaration could point: findings() and bare_literals()
    # are list builders, and a list builder gives the operator nothing to break. The decision each one makes is now a
    # named predicate with exactly one comparison in it, and the verdict reads that predicate:
    #   is_listed      - cell_form's rule is "is this token an id the index lists", asked twice per cell.
    #   baseline_moved - baseline_write's rule is "did a self-test move a baseline file's bytes".
    #   debt_moved     - keycode's rule is "do the tree's findings still agree with the baseline".
    # Inverting any of the three inverts the checker's answer, so the subject reds when its helper is broken, which is
    # the only thing that shows a checker can fail. THE SHAPE TO COPY: one predicate, one comparison, and a verdict that
    # reads the predicate and nothing else - a check whose decision is a `return 1 if x else 0` at the bottom of main()
    # cannot be audited by this operator at all. The count is 0 for each because the self-test's cases reach these
    # through findings()/run()/main() rather than calling them; the harness reads only the name.
    # THE TWO THE HARNESS CANNOT REACH, named here rather than declared, each measured rather than assumed:
    #   first_of_many_check.py  no invertible comparison anywhere outside self_test - scan(), main() and doc_lines()
    #                           all report "no invertible comparison inside the declared helper", so a declaration
    #                           would only prove its fixtures, which is the one thing the fixtures already prove.
    #   verdict_expr_check.py   main() DOES flip, and declaring it reds three shards with "declares a subject this
    #                           walk never visits": the walk does not carry the file, so there is nowhere for the
    #                           declaration to be exercised. A check the mutation walk never visits is the same class
    #                           as a check the gate never runs, one level down, and it is a finding rather than a gap
    #                           this file can close.
    # verdict_expr_check.py WAS the other file the walk could not reach, and it was not a missing fixture: its three
    # self-test cases were inline in main(), and the walk's subject set is every file with a top-level def
    # self_test(). They are a function now, so the walk visits the file (1 subject, 2 comparisons flipped) and the
    # declaration lands on main(), which flips.
    'verdict_expr_check.py':        ('is_bad', 0),
    'cell_form_check.py':           ('is_listed', 0),
    'baseline_write_check.py':      ('baseline_moved', 0),
    'keycode_check.py':             ('debt_moved', 0),
    'entry_preserve.py':            ('findings', 6),
    'gate_entry_cache.py':          ('verify', 7),
    'aggregate_expected_check.py':  ('check', 1),
    # SIX CALLS, one per source line the self-test's three fixtures carry - good.sh's three and bad.sh's three - because
    # resolve() is the only thing that decides what each of them is. The comparison the walk inverts is `if rel is not
    # None` at line 84: it decides whether a bare relative source path is resolved against the script's own directory, and
    # inverting it changes what the fixture's good.sh and bad.sh lines resolve to, so the self-test's
    # `len(found) == 3` no longer holds and the subject reds. The rule the check exists for is the next comparison down,
    # `'ok' if os.path.isfile(target) else 'missing'` - a path that does not exist reported as fine is how
    # `lib/dump.inc.sh"rds` reached a patch while bash -n and the definition count both passed it. Declaring scan()
    # instead would hand the operator the loop rather than the decision, which is what this table refuses.
    'source_path_check.py':         ('resolve', 6),
    # Sixteen calls, not the two this line read until 2026-12-16: the self_test drives check() over its fixtures, so the
    # count is what a wrapper around check() observes during the run. The old 2 matched neither the file's call sites
    # (seven) nor the calls (sixteen).
    'allowance_check.py':           ('check', 16),
    'allowance_entry_check.py':     ('check', 2),
    'anr_reader_check.py':          ('scan', 1),
    # FOUR CALLS, one per self-test case: the good form, the unguarded copy, the guard without the exemption, and the
    # NO-SIGNAL writer that is not this check's subject. findings_in holds the whole rule - which halves a copy must carry -
    # so an operator inverting any comparison in it reds at least one of the four.
    # FOUR CALL SITES, THREE CASES THAT CATCH A FLIP, and the two numbers are not supposed to agree: the self-test calls
    # findings_in once per case (four), while the harness's operator inverts one comparison in it and three of those four
    # cases notice. A reader comparing 4 to 3 has found the difference between a call count and a case count, not a bug.
    'emitter_guard_check.py':       ('findings_in', 4),
    'anr_setup_check.py':           ('check', 1),
    'build_guard.py':               ('guard', 1),
    'control_assert.py':            ('measured_verdict', 14),
    # THE TWO TOOLS LANDED ON 2026-12-15, declared rather than baselined: a tool added today is not admitted debt. Each
    # target is the function its self-test leans on and the one whose comparison an operator can invert.
    #   classify  decides FILE / COMMAND / TABLE / NONE for a cell, which is the whole verdict of the check; its
    #             self-test calls it through check() on four fixtures, one per shape, which is twelve classify calls in all
    #             (three per check), so the number beside it is 12 and not the four fixtures.
    #   probe     decides CLEAN / SELFREAD / UNRUNNABLE for a generator, which is the whole verdict of the instrument;
    #             its self-test drives it through check() on eleven fixtures, ten of which reach probe (one returns before
    #             it), so the number beside it is 10.
    'evidence_token_check.py':      ('classify', 12),
    # TEN CALLS, MEASURED BY WRAPPING probe() AND RUNNING THE self_test, which is the method the header states. This line
    # read 3 before QA's block pass (the fixture count then) and 1 for a few hours (a call-site count: `probe(` appears
    # once in the file, at :273 inside check()). Neither is the number the header asks for, and the site count is the one
    # that cannot answer the question the table exists for - one site entered once per fixture looks the same as a fixture
    # that touches the helper once.
    'generator_selfread_check.py':  ('probe', 10),
    # The two helpers below are the ANR arm's and the cold-start split's: each self_test drives its filter (or its
    # arithmetic) through the function named here, so breaking that function has to red the fixture.
    # SIX CALLS, MEASURED BY WRAPPING use_kind AND RUNNING THE self_test, which is the method the header states: the
    # fixture tree holds three needles and each is classified once in the real pass and once in the sabotaged pass that
    # proves the cases above can fail. use_kind decides required / conditional / unknown, which is the whole difference
    # between a red and a debt line here, so breaking it has to red the fixture.
    # FOUR CALLS, MEASURED BY WRAPPING artifacts_for() AND RUNNING THE self_test. use_kind was the first choice and the
    # harness refused it: "no invertible comparison inside the declared helper" - it decides with startswith() and a
    # regex, so there is no single operator to flip. artifacts_for decides with `dump + '.xml' not in filenames` and
    # `script not in p`, and flipping the first makes it skip the dump it was asked for, which is the red its case
    # expects.
    'needle_witness_check.py':      ('artifacts_for', 4),
    'anr_stallwatch.py':            ('watch_file', 2),
    # The window arithmetic is the helper this self_test drives: every case asks it which moment a stall belongs to and
    # whether the leg's own hold is accounted for, so breaking window_report has to red the fixture.
    'anr_window.py':                ('window_report', 2),
    'cold_start_split.py':          ('split', 11),
    # The declaration readers' one shared decision is which reader disagrees with which: every case asks
    # reader_problems() whether a cell's plain list and its clauses name the same ids, so breaking that has to red it.
    # The flip detector is the whole rule of the guard added after 017ca5f0: every case asks flip_of() whether two texts
    # differ by exactly one comparison operator, so breaking that comparison has to red the fixture.
    'committed_mutation_check.py':  ('flip_of', 2),
    'lib_closure_check.py':         ('baseline_problem', 3),
    'lib_entries_check.py':         ('findings', 7),
    'aggregator_check.py':          ('problems', 6),
    'declaration_check.py':         ('reader_problems', 7),
    'control_legs_check.py':        ('check', 6),
    'control_matrix.py':            ('check', 7),
    'doc_citations.py':             ('check_doc', 11),
    # run() has no invertible comparison; violations_in() is what finds them, and it flips.
    'dump_anchor_lint.py':          ('violations_in', 0),
    # The ratchet's own decision is the helper this self-test drives: every case asks verdict() whether a
    # duration sits within the factor of its baseline, so inverting that comparison has to red the fixture.
    'emit_cost_check.py':           ('verdict', 6),
    'emitter_args_check.py':        ('arity_of', 4),
    # The pair decision is what this self_test drives: every case builds a tree and asks run() whether a definition
    # shadows the provider its file sources, so breaking that comparison has to red the fixture.
    'emitter_shadow_check.py':      ('classify', 12),
    # The budget reader's own decision: every case asks problems() whether the file's numbers and dates decide the verdict.
    'plain_copies_check.py':        ('problems', 7),
    # row_dup_check's subject is the one verdict rule: a repeated id with two different verdicts is a conflict, and the
    # same verdict twice is a note. classify() is what its self_test leans on (five calls, measured by wrapping it and
    # running the self_test on 2026-12-17) and it holds the comparison an operator can invert - the seen-verdict test.
    'row_dup_check.py':             ('classify', 5),
    'env_reads_check.py':           ('check_workflow', 1),
    'evidence_cell_lint.py':        ('run', 2),
    # EIGHT CALLS, one per self-test case, measured by wrapping it and running the self_test on 2026-12-19 - and the
    # target is strip_substitutions() rather than judge(), because judge() holds its rule in membership tests (name
    # not in EMITTERS, tok in names) and the operator does not invert In. strip_substitutions is what judge() calls
    # once per cell, and breaking it is a real defect the fixture catches: without it a token inside $(...) reads as
    # the cell's own text, and the case that proves the run publishes what the command prints goes red.
    'evidence_product_name_lint.py': ('strip_substitutions', 8),
    'gate_entry_check.py':          ('sources_hash', 3),
    # scan() has no invertible comparison, so the declaration that stood here could never be exercised: the harness
    # said so in its own words, "no invertible comparison inside the declared helper scan()". defs_of() is the function
    # that finds the definitions, which is what this check's answer turns on, and it flips.
    'helper_defs_check.py':         ('defs_of', 0),
    # resolve_tree is the function this subject's self_test leans on hardest: seven calls, because every case builds a
    # tree, resolves it and compares two resolutions. Breaking it is what the body-drift check exists to catch, so a
    # fixture that stayed green with resolve_tree broken would be a fixture that agrees with the check.
    'helper_body_drift.py':         ('resolve_tree', 7),
    # problems() is the whole judgement in this check - it decides what is gated, what is named debt and what is a
    # silent hole - and the self-test enters it once per case, five times.
    'dispatched_rows_check.py':     ('problems', 5),
    'host_all.py':                  ('run_checks', 1),
    'hotenc_bytes.py':              ('check_file', 4),
    # The lint that found 198 line counts over single-line dumps. Its self-test drives findings_in() four times - the
    # bad line, the occurrence count, the log line count, the exemption - so breaking that scan has to red the fixture.
    'single_line_count_check.py':   ('findings_in', 4),
    'ledger_collect.py':            ('parse_rows', 10),
    # The ledger generator's parser is what its self-test drives: every case reads the rows it returns from a results
    # table, so breaking that parse has to red the fixture. Its self-test also had to learn to red at all - it returned
    # 0 when exactly one case failed, so no flip could be seen through its exit status.
    'ledger_from_artifacts.py':     ('rows_from_results', 1),
    # manual_ids() has no invertible comparison; defects() is the function whose answer the check is, and it flips.
    'manual_guard.py':              ('defects', 0),
    'matrix_counts.py':             ('blessed', 1),
    'mutation_harness.py':          ('run', 2),
    'palcmd_check.py':              ('load_weights', 1),
    'palette_chord_check.py':       ('check', 1),
    'parse_written.py':             ('check_paths', 1),
    # FOUR CALLS, one per self-test case (the six-cell fixture, the duplicate, the short row, and the case
    # that the red names the row and its line), counted from the check() calls its self_test makes. check()
    # holds the rule under test - a row's cell count against the expected six - so inverting that comparison
    # reds the fixture. Declared on the commit that adds the tool: a tool added today is not admitted debt.
    # EIGHT CALLS: one per fixture the self-test builds (clean, duplicate, two branches, two classes, top level plus
    # conditional, @overload, unparseable) and one more for the sentence case that reads the red back. scan() holds every
    # comparison under test - what is a duplicate, what is legal, what this check will not decide - so inverting any of
    # them reds a fixture. Declared on the commit that adds the tool: a tool added today is not admitted debt.
    'py_dupdef_check.py':           ('scan', 8),
    # FIVE CALLS, one per case its self-test builds (fresh, drifted, short hash, missing script, no script). judge()
    # holds every comparison under test - the recorded hash against the tree's, the length of a hash, and whether the
    # script is in the tree at all - so inverting any of them reds a case rather than the fixture. Declared on the
    # commit that adds the tool, for the same reason as the two above.
    'entry_drift_check.py':         ('judge', 5),
    # SEVEN CALLS, one per case its self-test builds (an artificial FAIL row, a green ledger, a header with no data row,
    # rows that all refused, a MANUAL row, no file at all, and a PASS row whose evidence carries the word FAIL). gate()
    # holds every comparison under test - the file's presence, the FAIL count, the PASS count - so inverting one of them
    # reds a case rather than the fixture. Declared on the commit that adds the tool: a tool added today is not debt.
    'row_gate.py':                  ('gate', 7),
    # NO COUNT, BECAUSE THE COUNT SAYS NOTHING HERE: gates() is called once per job per case (20 jobs, five cases), and
    # the property an operator can break is the one comparison inside it - a step's `if:` against 'always()'. Inverted,
    # every gate reads as unconditional, and the case that requires a missing if: always() to be named goes red.
    'row_gate_wiring_check.py':     ('gates', 0),
    'row_cells_check.py':           ('check', 4),
    'row_population_check.py':      ('check_index', 5),
    # Three calls: one per fixture the self-test builds (a row script that sources the helper, one that does not, and a
    # script that emits no rows at all), each asking gaps() what it finds in that tree.
    'provenance_gap_check.py':      ('gaps', 3),
    # THE JOB TEST IS THE WHOLE CHECK, AND IT IS ONE COMPARISON: a device job that names QA_PRODUCT_SHA passes, and inverted
    # every job passes, so the fixture that expects a device job without the sha to be a finding stops being one. One call
    # per fixture case - findings() asks this once for each of the five - measured by running the self-test.
    'provenance_job_check.py':      ('job_passes_sha', 5),
    # The guard is the predicate the fixtures judge: breaking it reports a guarded site as a finding, which the
    # 'guarded_by_s' fixture refuses. One call per reading it sees, so no fixed count is claimed.
    'verdict_reading_guard_check.py': ('_guarded', 0),
    # rule_mutation's subject is the two refusals: "a rule that matched nothing" and "a restore with no state" are both
    # inverted comparisons, and either one flipped makes the self-test report a clean run over a mutation that changed
    # nothing. apply_rule is the function that carries them.
    'rule_mutation.py':             ('apply_rule', 0),
    # unit_test_rule_leg's subject is the leg itself: leg() is what runs the named class twice and turns the four outcomes
    # (pass/pass, pass/fail, already-red, abstain) into exit codes. Its self-test calls leg() six times, once per outcome.
    'unit_test_rule_leg.py':        ('leg', 6),
    # grep_prefix_check's subject is is_prefix(): the conditions that decide whether a pattern is a hazard. The count is
    # calls made by the self-test, measured by wrapping is_prefix and running it on 2026-12-25: 46, up from 7 when the
    # determinism cases were added - each of those calls findings() over a three-file fixture, which is three patterns
    # against the rest of the universe.
    'grep_prefix_check.py':         ('is_prefix', 46),
    # swallowed_read_check's subject is the walk itself: findings_in() is what decides whether a site is a finding, and
    # its self-test calls it six times, once per disposition.
    'swallowed_read_check.py':      ('use_kind', 8),
    # The past-date test is the whole check: inverted, a future date reads as passed and the fixture reds.
    'review_date_check.py':         ('passed', 0),
    # scan() has no invertible comparison; reads() is the reading the check is, and it flips.
    'unassigned_reads_check.py':    ('reads', 0),
    'fresh_def_lint.py':            ('scan', 0),
    # The reason test is what makes an exemption honest: inverted, a rule with no reason counts as a rule and the
    # 'rule_without_a_reason' fixture reds.
    'orphan_check_check.py':        ('rules', 0),
    'verdict_arg_check.py':         ('verdict_defects', 1),
    'wf_lint.py':                   ('lint_text', 1),
    'window_lint.py':               ('unwindowed', 1),

    # ---- shell: the file the subject sources, which is the helper under test
    'palette_rows_selftest.sh':     ('lib/palette_rows.inc.sh', 'the palette row count that decides between an abstention and a verdict, and the sentence each state leaves'),
    'bracket_selftest.sh':          ('bracket_rows.sh', 'the F18 bracket predicate the rows judge with'),
    # THE DBG1 PREDICATE, WHICH THE FIXTURE DRIVES THROUGH A REAL pdb IN THE THREE STATES THE DEVICE ROW HAS TO TELL APART.
    # It was absent from this table and the operator reported it as a finding the moment a shard boundary moved onto it -
    # an absent declaration is a finding, not a pass, and this one had been carried by which shard happened to hold it.
    'debug_row_selftest.sh':        ('debug_rows.sh', 'the DBG1 predicate the pdb fixture drives: route on, route off and F9 off'),
    'saf_folder_selftest.sh':       ('lib/saf_folder.inc.sh', 'the folder grant and its read-back: saf_read_back, saf_open_folder and the bar guard'),
    'doc_sts_selftest.sh':          ('lib/doc_sts.inc.sh', "the status line's language and position readers: doc_sts_line, doc_sts_pos, doc_sts_verdict"),
    # The population finder is the helper: with its `len(named) > 0` inverted, no step is a check, both fixture
    # populations come back empty, and the self-test reds - which is what makes this file's cases provable.
    'skippable_steps_check.py':     ('walk', 1),
    # body_of() is the parser both rules rest on: with its `depth == 0` inverted it never returns a body, every copy
    # becomes invisible, and the self-test's copy case reds.
    'lib_shadow_check.py':          ('body_of', 1),
    # classify() is where the rule lives: with its `len(args) < slot + 1` inverted, every well-formed call reads as
    # short, every finding becomes unjudged, and the self-test's both-directions case reds.
    'emitter_slot_shape_check.py':  ('classify', 1),
    # It declares lib/consume.inc.sh, which is not on the tree: the pair the fixture actually drives is f19_pair.inc.sh,
    # extracted from it by the test. A declaration naming a file that does not exist is a leg that cannot fire, which is
    # what the harness now reds on.
    'f19_dumpfail_selftest.sh':     ('f19_pair.inc.sh', 'the openfix/consumer pair the F19 rows carry, extracted from it'),
    'logcount_selftest.sh':         ('lib/logcount.inc.sh', 'the mark/count helper every row windows with'),
    # fgsnap/fg_wait ARE THE WHOLE SUBJECT, and the two properties that decide whether a row's foreground fact is real:
    # the device dump is removed before one is taken, so a failed dump yields no packages rather than the last screen's,
    # and the adb is the CALLER's $ADB rather than a bare `adb` that probes whichever device adb picked. Break either and
    # the self-test's stale-file case or its $ADB case disagrees with its expectation - which is the walk reaching the
    # decision, not the print beside it. The second defect was live in this library while ready.inc.sh's copy of the same
    # probe had it right, so the declaration is also the record of what the unification fixed.
    'fgsnap_selftest.sh':           ('lib/fgsnap.inc.sh', 'the foreground probe and its retry: fgsnap and fg_wait'),
    'ux1_welcome_selftest.sh':      ('lib/welcome_tree.inc.sh', 'the reads the Welcome row judges with: rd() keeping the grep exit status, and the branch that turns a failed read into an abstention naming the file'),
    'tsw_selftest.sh':              ('lib/tsw.inc.sh', "the wait a root switch's next keystroke goes through: wait_shell_ready, which TSW-AFTER now waits on"),
    'lsp_witness_selftest.sh':      ('lib/lsp_lines.inc.sh', 'the LSP line readers the keymap row judges with: lsp_term and lsp_typedefs'),
    'gitcmd_selftest.sh':           ('gitcmd_rows.sh', 'the four log predicates the git rows judge with'),
    'python_lsp_selftest.sh':       ('python_lsp_rows.sh', 'the LSP row predicates'),
    'r12_hover_selftest.sh':        ('r12_hover_pred.sh', 'the R12-HOVER verdict'),
    'type_verified_selftest.sh':    ('lib/type_verified.inc.sh', 'the typing helper the caret rows adopt'),
    'pty_texts_selftest.sh':        ('lib/text_attrs.inc.sh', 'the node reader every pty row now reads the screen through'),
    # The palette-band row measures with the enclosing-node reader, so a flip in that reader has to make its own cases red.
    'text_attrs_selftest.sh':       ('lib/text_attrs.inc.sh', 'the enclosing-node reader the palette-band row measures with'),
    # THE FILE THE FIXTURE ACTUALLY RUNS. gap_evidence_selftest.sh sources lib/row_evidence.inc.sh and calls
    # row_evidence_missing itself; it never executes gap_rows.sh, and its relationship to that script is four greps (the
    # source line, resg, the row_evidence_missing call, and the count of rows that go through resg). Naming gap_rows.sh
    # here was naming the file the verdict APPLIES to, not the file the fixture RUNS - so the walk tried to flip
    # comparisons in a script that never ran and nothing could go red. The row that says gap_rows uses the arm is the
    # greps' job, in the fixture, where they already are.
    'gap_evidence_selftest.sh':     ('lib/row_evidence.inc.sh', 'the evidence arm itself: row_evidence_missing, which turns a cited file this run did not finish writing into a missing token'),
    # THE PREDICATE ITSELF. This one's subject is the library: popup_items_probe, whose answer is whether a window full of
    # MEMBERS was showing. The sabotage switch restores the pre-patch predicate (items and a showing carrier, members never
    # consulted), which is the window a dot publishing the snippet pack draws - case 1 reds on it.
    'popup_publish_selftest.sh': ('lib/popup_publish.inc.sh', 'the publish-route reader: popup_publish_state, which separates a superseded publish from one whose request was cancelled'),
    'popup_items_selftest.sh':      ('lib/popup_items.inc.sh', 'the popup predicate the completion and popup-items rows stand on: popup_items_probe'),
    'input_checked_selftest.sh':    ('lib/input_checked.inc.sh', 'the input watch the shared writer installs for every row that sources it'),
    'keymap_keycodes_selftest.sh':  ('lib/keycodes.inc.sh', 'the keycode map every chord the keymap row presses is resolved through'),
    # kp-237's fixture drives the library's certified dump: the file this call just wrote, or nothing at all.
    'fresh_certified_selftest.sh':  ('lib/ready.inc.sh', 'the certified dump read every converted member waits through'),
    'pty_vline_selftest.sh':        ('lib/type_verified.inc.sh', 'the typing helper vline() drives: type, read back, retry with the suffix'),
    # kp-239's fixture asks four checks the same question from this tree's root and from an unrelated directory. The
    # reader whose answer it compares is helper_defs_check.py, and the comparison that decides it is the one that makes
    # the check chdir to its own tree: invert that and the away leg scans nothing, the two answers differ, and the world
    # reds - which is the bug the fixture exists to catch, so the declaration is aimed at the defect rather than beside it.
    'check_root_selftest.sh':       ('helper_defs_check.py', 'the check that must read its own tree from any directory'),
    'row_window_selftest.sh':       ('lib/anr.inc.sh', 'the shared crash reader it extracts and drives'),
    'row_guard_selftest.sh':        ('lib/row_cells.inc.sh', 'the row guard and emitter it sources and drives with adb stubbed'),
    # The one bounded retry on a typed terminal line: the discard branch is the whole design, so a flip of the test that
    # decides whether a retry may run at all has to red the fixture that drives both branches.
    'vline_retry_selftest.sh':      ('lib/vline_retry.inc.sh', 'the retry helper it drives with vline and the discard stubbed'),
    'shell_assert_selftest.sh':     ('lib/shell_assert.inc.sh', 'the shell guard it drives with the two recorded dumps as fixtures'),
    # THE HELPER THAT RETIRES THE ASSERTION THAT COULD NOT FIRE. Three runs of lsp_rename_cross_rows.sh carried an assertion
    # that appended a complaint to a string and then tested the string for something else, so the third run renamed 'print'
    # to 'welcome' and its CONTROL row passed. first_failure() reports the first false condition by name; break it and the
    # fixture reds on the case that matters - a later false shadowing an earlier one.
    'expect_selftest.sh':           ('lib/expect.inc.sh', 'the named-condition helper it drives through eight cases, including the shadowing case'),
    # The precondition row shape and its overridable close: the fixture extracts four callers' own bodies and drives them
    # through precondition_row, so breaking it has to red the fixture.
    'row_precondition_selftest.sh': ('lib/row_precondition.inc.sh', 'the row a script writes when it could not reach its subject, driven through four callers own bodies'),
    # BOTH ARE THE SAME MISS, ON THE TWO FIXTURES THAT WENT IN WITH THE SWEEP. unrun_rows_selftest drives the stop-time
    # flush by sourcing lib/unrun_rows.inc.sh in a subshell and calling unrun_rows_flush on a script it writes itself, so
    # the file it runs is the declaration: the flush's own reader of the emitter call sites is what decides which ids get a
    # row, and a comparison flipped inside it makes the cases that require a row disagree. row_evidence_sweep_selftest does
    # the same with lib/row_evidence_sweep.inc.sh: it runs row_evidence_sweep against an output directory it builds, so the
    # sweep's own decision - a cited name the run did not write stops being a verdict - is the thing to break. Without these
    # two lines the harness walked both subjects, could not break anything, and reported them as cannot-be-made-to-fail.
    'unrun_rows_selftest.sh':       ('lib/unrun_rows.inc.sh', 'the stop-time flush every declaring script runs at exit: unrun_rows_flush and the emitter reader behind it'),
    # THE READER IS LIFTED OUT OF THE ROW SCRIPT, so the file it is flipped through is the row script itself: a
    # fixture that re-implements the reader proves what this file believes, not what the row does.
    'trig_reader_selftest.sh':       ('merged_flip_rows.sh', 'the accept rows\' trigger reader: trig(), which decides whether the editor buffer ENDS with the typed trigger'),
    'row_evidence_sweep_selftest.sh': ('lib/row_evidence_sweep.inc.sh', 'the exit sweep that turns a row citing a file this run never wrote into NO-SIGNAL: row_evidence_sweep'),
    # THE CHAIN'S OWN STEPS, and the file the fixture actually runs: exit_chain_selftest.sh sources
    # lib/exit_chain.inc.sh and drives exit_chain_run with three stubs, so the comparisons that decide whether a step is
    # skipped are the ones inside exit_chain_run. Flipping its `|| true` on any of the three makes a case that requires
    # the next step red, which is the walk reaching the defect rather than a line beside it.
    'exit_chain_selftest.sh':       ('lib/exit_chain.inc.sh', 'the exit handler every converted script installs: exit_chain_run, which flushes, sweeps and restores and may drop none of them'),
    # THE FOUR BELOW WERE BUILT TODAY AND DECLARED LATE. prepush said it plainly: each is a harness that could not be made
    # to fail and was in no baseline - the same family as every other finding of 2026-12-26, an instrument nobody has shown
    # can red. Each target is the decision the subject exists to test, not a line beside it.
    'adb_argv_selftest.sh':         ('lib/adb_argv.inc.sh', 'adb_argv(), the reader that turns ADB into an argv array: the sixteen cases drive it and a wrong split reds them'),
    'env_precondition_selftest.sh': ('lib/env_precondition.inc.sh', 'the precondition guard that asks the device once and names what is missing: the cases drive a fake adb through it'),
    'adb_shape_check.py':           ('shapes', 'shapes(), the classifier that decides whether an adb call carries its arguments as one quoted word: its self_test drives it on both shapes and on the sabotage switch'),
    'dup_toplevel_check.py':        ('scan', 'scan(), the walk that records each top-level declaration by package: its self_test drives it on a cross-directory collision in one package, on the legal same-name-different-package case, and on a nested declaration that must not be counted'),
    'row_evidence_sweep.py':        ('main', 'the decision main() makes over the ledger, where a cited name this run did not write stops being a verdict: row_evidence_sweep_selftest runs it against an output directory it builds'),
    'anr_stall_cell_selftest.sh':   ('lib/anr_stall_cell.inc.sh', 'the clause an anr-stall leg that never fired owes its reader'),
    # The framework's dispatch-timeout line is this app's only if the line names it. anr_fw_selftest.sh drives the shell
    # predicate and the two readers that use it, against the same fixture pair anr_stallwatch.py is proved on.
    'anr_fw_selftest.sh':           ('lib/anr_fw.inc.sh', 'the framework-timeout attribution every anr reader decides a verdict with'),
    'ready_clock_selftest.sh':      ('lib/ready.inc.sh', 'the clock every cold-start step is measured with'),
    # prepush's self_test is the derivation guard: the helper it calls most is missing(), the one that names a subject a
    # pre-push pass would skip. Breaking it has to red the guard, or the guard is not reading the thing it claims.
    'prepush.py':                   ('missing', 3),
    # TWO SUBJECTS THAT DRIVE THEMSELVES AS A SUBPROCESS, which is why their count is not a count of calls. The helper
    # operator writes its mutated copy as _hmut_<stem>.py into a MIRROR of tools/qa outside the tree and runs that copy's
    # --self-test, so a comparison flipped inside the function named here is executed by the very process the cases spawn
    # - the flip lands where the case reads it even though self_test never calls it in-process.
    # IF THE COPY'S __file__ IS THE REAL SUBJECT'S PATH, NONE OF THIS WORKS AND IT FAILS SILENTLY. The cases run
    # `python3 os.path.abspath(__file__)`; a copy told it lives at the real path re-runs the ORIGINAL file in that child,
    # the child agrees with the baseline, and every comparison reports NO FLIP - the walk then says "the fixture is not
    # reading what it claims" about a fixture that is reading exactly what it claims. That is what happened on
    # 2026-12-25 for anr_window.py and it looked like a defect in the fixture for an hour. The declared name is the function every
    # case goes through: lint() for the reader pinner (three cases, each a whole corpus read) and validate() for the
    # fixture linter (every rule in SELFTEST_TREE is a red it has to produce).
    # The shared source-line resolver: every case asks it whether a line is a source line, so the helper under test is the
    # one that answers.
    # The step map's whole job is turning a Checks cell into criterion-to-ids pairs, so that is the helper its cases drive.
    'step_map.py':                  ('step_of_id', 6),
    'lib_src_lines.py':             ('resolves_to', 10),
    'reader_lint.py':               ('lint', 3),
    'fixture_lint.py':              ('validate', 0),
    # ---- FOUR SUBJECTS THAT ARRIVED WITHOUT A DECLARATION, EACH FOUND BY THE SHARD THAT WALKED ONTO IT. The rule this
    # table states - a new checker carries its target in the same patch - was not applied to any of the four, so prepush
    # reported each as "cannot be made to fail, and is in no baseline" on shards 7, 12, 15 and 20 of 26 of the 22-commit
    # stack (2026-12-26). Fixed here rather than baselined: they are new subjects, and new debt gets fixed.
    #
    # esctap_ok() IS THE VERDICT ITSELF, read out of the row script by sed and driven on three cases. Its whole decision
    # is `[ "$1" = yes ]` - a tap that missed is NO-SIGNAL - so inverting that one comparison turns a landed tap into
    # nosignal and the self-test's second and third cases disagree with their expectations.
    'esctap_verdict_selftest.sh':   ('merged_flip_rows.sh', 'esctap_ok: the missed-tap verdict the fixture extracts and drives, whose `[ "$1" = yes ]` is the decision'),
    # rtverdict() IS THE VERDICT: the empty read outranks the missing trigger, the missing trigger outranks the deltas.
    # Invert either `= no` and a trigger that never landed stops abstaining, so the fixture's phase-1 and phase-2 cases
    # disagree with their expectations.
    'rt_verdict_selftest.sh':       ('merged_flip_rows.sh', 'rtverdict: the read-then-trigger-then-deltas verdict the fixture extracts and drives, whose `[ "$2" = no ] || [ "$3" = no ]` is the trigger decision'),
    # THE GRANT GUARD IS ONE `if [ "$GRANT_OK" != 1 ]` AND EIGHT ABSTENTIONS BEHIND IT. Inverted, the guard emits every
    # tree-dependent NO-SIGNAL when the grant DID land, so the case asserting an empty `got1` reds.
    'folder_grant_guard_selftest.sh': ('folder_open_rows.sh', 'the GRANT_OK guard block the fixture extracts and drives: no grant means the eight tree rows abstain'),
    # FIVE SUBJECTS THAT HAD NO DECLARATION, EACH VERIFIED BY RUNNING THE OPERATOR RATHER THAN BY READING THE NAME:
    # `mutation_harness.py --helper --only <subject>` and the flip it printed.
    'anr_dismiss_selftest.sh':      ('lib/anr.inc.sh', 'dismiss_anr and the dump reader it calls: every case plants a dump and asks the lib what it makes of it'),
    'install_stop_selftest.sh':     ('lib/apk_arg.inc.sh', 'install_or_stop, which the fixture drives by sourcing the lib and calling it with a fake adb on PATH'),
    'saf_picker_state_selftest.sh': ('lib/saf_picker_state.inc.sh', 'picker_state and the PICKER_STATE_WHY it writes: every case reads the state and the sentence it leaves'),
    'tapt_effect_selftest.sh':      ('lib/screen.inc.sh', 'tapt_effect: whether a tap that returned 0 actually changed the screen, which is the decision every case here turns on'),
    # throttle_burst_line_selftest.sh IS NOT HERE AND IS IN THE BASELINE INSTEAD. It reads a BLOCK, not a library:
    # PYT0..PYT_POP out of completion_ime_rows.sh, and the block is a sequence of commands with no comparison in it for
    # the shell operator to invert. Declaring the row script does not help - the operator tried all 76 comparisons in it
    # and the three data mutations, and every one left the fixture green, because the fixture reads that file's TEXT and
    # not its logic. That is kind C in helper_targets_baseline.txt, where it is named and counted rather than excused by
    # a declaration that cannot act.
    # baseline_problem() IS THE VERDICT REPORT() RETURNS, AND IT IS ONE COMPARISON: `declared != len(base)`. Every one of
    # the self-test's seven cases calls report(), report() calls this, so inverting it makes a fixture tree with a
    # correctly sized baseline report RED and the case that expects rc 0 gets 1. report() itself has no invertible
    # comparison for the operator to reach - it branches on truthiness - which is why the declaration names this one.
    'arm_preamble_check.py':        ('baseline_problem', 7),
}
