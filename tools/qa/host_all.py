#!/usr/bin/env python3
"""Run every host check, all of them, and print one line per check.

WHY THIS EXISTS
  The host job was a list of steps, and a step that fails stops the job. On 2026-12-07 control_legs_check red'd on
  the r03 leg - a known, named red - and every check behind it never ran: six of them, including a brand-new one
  whose whole point was to be seen. The job said "failure at control_legs" and told a reader less than it appeared
  to, because the absence of the later checks looks the same as their being fine.

  So the checks run from here instead: each one runs whatever the ones before it did, and the job fails at the end
  with a table that names every check's state. A known red costs one line, not the rest of the run.

WHAT IT DOES NOT DO
  It does not judge a check's meaning - a check's own exit status is its verdict, exactly as it was as a step. It
  also does not skip: there is no list of checks that are allowed to fail here, because a check that is known to be
  red is still a check that must be seen to be red.

USAGE
  python3 tools/qa/host_all.py              run every check, print the table, exit 1 if any failed
  python3 tools/qa/host_all.py --self-test  prove a failing check does not stop the ones behind it
  python3 tools/qa/host_all.py --only NAME  run one check by name (a reader's convenience, not a gate)
"""
import os
import subprocess
import sys
import hashlib
import time

PY = sys.executable or 'python3'


def bash(cmd):
    return ['bash', '-c', cmd]


# HOW MANY SLICES THE HELPER WALK IS CUT INTO. It is a constant because the rows are generated from it, so the name of a
# shard and the slice it runs cannot drift apart, and the number is changed in one place with its measurement.
HELPER_SHARDS = 26
# How many slices the case walk is cut into. 166 subjects at 3.1 s each was 515 s as one subject; eight slices are about
# 64 s each and fit a runner's wall with room for the subject that ran before them.
CASE_SHARDS = 8

# label, argv, options. expect_fail marks a check whose verdict is a non-zero exit (a sabotage run that must red).
CHECKS = [
    # THE PRE-PUSH PASS IS THE HOST'S OWN SET OR IT IS NOTHING. prepush.py derives its subjects from this registry, so
    # a check added here is in the pre-push pass for free; its self-test proves the derivation cannot skip one.
    ('pre-push derives its subjects from this registry', [PY, 'tools/qa/prepush.py', '--self-test'], {}),
    # THE DECLARATION READERS AND THE DENOMINATOR. Three readers failed silently in one pass on 2026-12-14 - hyphen-less ids,
    # two readers of one Checks cell disagreeing, and non-integer days dropped from the denominator - so the guard is an
    # equality between two readers rather than a fourth fix to either. The cell that declares ids and answers none of them
    # is COUNTED here, not failed: that is the declaration pass in progress, and a red that means "work in progress" is a
    # red people learn to ignore.
    # THE COMMIT IDENTITY, IN THE GATE AND IN PREPUSH. The rule has been recorded since 2026-11-29 and nothing
    # enforced it; the 2026-12-20 audit found 130 of 2426 commits on main under another author or committer. It is
    # registered here so the gate runs it and so prepush derives it (prepush imports THIS registry).
    # A FUNCTION NAME DEFINED TWICE IN lib/*.inc.sh. Bash runs the last definition and every call site reads it, which
    # is how text_attrs_node broke nine call sites on 2026-12-20 and how mark_written came to be copied three times.
    ('duplicate definitions', [PY, 'tools/qa/dupdef_check.py'], {}),
    # THE CHORD TABLE AND THE BRANCHES THAT ANSWER IT. dupdef_check reads bash, py_dupdef_check reads Python, and
    # neither can see the two shapes this one reads: a chord assigned to two commands, and a chord advertised with
    # Shift whose handler branch never tests Shift. Both shipped on 2026-12-25 - Ctrl+Shift+M is assigned to two
    # commands, and Ctrl+Shift+W closed the active tab while the palette advertised Terminal: Close Terminal.
    # A CHECKER NOBODY GATES PRODUCES NO VERDICT, and this one was in the tree, green on the host, and named by nothing:
    # six call sites of publishSnippetRows/publishPlan, six guarded, zero unguarded - a debt of one line of wiring rather
    # than of a checker being written. gate_coverage_check counted it as ungated and this line pays that debt; the count
    # moved from 4 to 3 because the checker was WIRED, not because the checker was weakened.
    ('snippet gate check', [PY, 'tools/qa/snippet_gate_check.py'], {}),
    ('chord check', [PY, 'tools/qa/chord_check.py'], {}),
    ('chord check self-test', [PY, 'tools/qa/chord_check.py', '--self-test'], {}),
    # A PREDICATE THAT REFUSES A CORRECT PICKER CANNOT BE CAUGHT BY A ROW RUNNING ON ONE, because the row reports the
    # refusal as a fact about the product - five groups did exactly that on 2026-12-25.
    ('picker settle self-test', bash('PICKER_SELFTEST=1 bash tools/qa/lib/picker.inc.sh'), {}),
    # A FRAME READER THAT CANNOT BE SATISFIED ON A DEVICE abstains every run: four GAP rows did, on a length equation one
    # device's screencap header never matches.
    ('row evidence frame self-test', bash('ROW_EVIDENCE_SELFTEST=1 bash tools/qa/lib/row_evidence.inc.sh'), {}),
    ('duplicate definitions self-test', [PY, 'tools/qa/dupdef_selftest.py'], {}),
    ('clamp position self-test', [PY, 'tools/qa/clamp_position_selftest.py'], {}),
    # THE SAME QUESTION ONE LANGUAGE OVER. dupdef_check reads bash includes and cannot see inside a .py file, so a
    # Python reader that defines a top-level name twice was outside every check on the tree until this one: ast.Module.body
    # is exactly what runs at import, so the second definition wins and the first is dead code nothing calls.
    # THE TWO NUMBERINGS. The editor counts lines by '\n' and sends those numbers; str.splitlines() and parso also break on
    # a stray '\r', '\x0c' and '\u2028', so one stray byte made every line number one higher on the python side and a
    # request about line N was answered for N-1 - clamped into range, so it did not fail, it answered about the wrong line.
    # That is ACCEPT-PY-MEMBER-DOT's globals-instead-of-members on a device. This check holds the module, its length
    # arithmetic and the callers that would otherwise re-split the source themselves.
    ('completer lines', [PY, 'tools/qa/completer_lines_check.py'], {}),
    ('completer lines self-test', [PY, 'tools/qa/completer_lines_check.py', '--selftest'], {}),
    ('python duplicate definitions', [PY, 'tools/qa/py_dupdef_check.py'], {}),
    ('python duplicate definitions self-test', [PY, 'tools/qa/py_dupdef_check.py', '--self-test'], {}),
    ('LSP witness lines, parsed from the committed excerpt', bash(
        'bash tools/qa/lsp_witness_selftest.sh\n'
        'SABOTAGE=1 bash tools/qa/lsp_witness_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    ('commit identity check', [PY, 'tools/qa/commit_identity_check.py'], {}),
    ('commit identity check self-test', [PY, 'tools/qa/commit_identity_check.py', '--self-test'], {}),
    ('declaration check', [PY, 'tools/qa/declaration_check.py'], {}),
    ('declaration check self-test', [PY, 'tools/qa/declaration_check.py', '--self-test'], {}),
    # A LANDING THAT CHANGES A SCRIPT MAKES ITS GATE ENTRY STALE, AND NOTHING SAID SO BEFORE THE PUSH. Run 50801711119
    # redded at gate-entry-post with thirteen of them. The hash cannot be rewritten from the tree - it records the bytes
    # that ran - so this says which entries are waiting for the next green run, and reds only a record that names no
    # file at all, which no run can re-baseline.
    ('entry drift', [PY, 'tools/qa/entry_drift_check.py'], {}),
    ('entry drift self-test', [PY, 'tools/qa/entry_drift_check.py', '--self-test'], {}),
    # THE LEDGER A CERTIFICATE CITES MUST BE REPRODUCIBLE BY SOMEONE WHO WAS NOT THERE. This is the generator: the one-off
    # extract that wrote 249 rows for a run that wrote 262 kept ids with ^[A-Z0-9][A-Z0-9_-]*$ and dropped every lowercase
    # suffix. The self-test is what the gate can run (the fetch needs a token, and a check that needs one must say so
    # rather than pass quietly).
    ('ledger from artifacts self-test', [PY, 'tools/qa/ledger_from_artifacts.py', '--self-test'], {}),
    # THE OFFLINE HALF OF THE GATE ENTRY CHECK, AND IT NO LONGER RUNS HERE. gate_entry_check reads each entry's ledger from
    # the run, so it needs a token and GITHUB_REPOSITORY and cannot run before a dispatch - which is how a refreshed entry
    # went out with every closure blob recomputed and sources_sha256 left at its old value, reding gate-entry twenty seconds
    # into run 49284721818. entry_fields_check reads the four fields an entry can be checked on with the tree alone, and the
    # tree it has to read is the one THIS RUN re-certified, not the one before it: run at the top of the graph, it reds a
    # commit that edits a gate member's script on bytes the same run then refreshes, so a correct commit could never pass.
    # It now runs in qa-full-gate.yml's gate-entry-post, after gate_entry_block.py --write has refreshed the entries, and
    # the check is not relaxed there - it still refuses an entry naming bytes the tree does not have. Its self-test stays
    # here, because a check nothing runs locally is a check nobody has, and the self-test is what proves the refusal.
    ('entry fields check self-test', [PY, 'tools/qa/entry_fields_check.py', '--self-test'], {}),
    # THE RECORD'S OWN CONSISTENCY IS THE HALF A PUSH CAN CHECK. script_sha256 records the bytes that ran at run_commit,
    # so a landing that changes a script makes the record legitimately stale, and the next green gate run is what
    # re-baselines it - which the push has to happen for. Red that at push and the landing that necessitates the
    # re-record is the one thing the check forbids. So the push asks what a push can answer: every block field is present
    # and shaped like what it claims. Hash-against-tree stays in the full check, which the gate's post step runs, where a
    # red means the tree moved and a re-record is owed. That distinction is written into --record-only's own docstring,
    # because the next person to read this file will see a check that could obviously compare one more thing.
    ('entry records are complete and shaped', [PY, 'tools/qa/entry_fields_check.py', '--record-only'], {}),
    ('wf_lint', [PY, 'tools/qa/wf_lint.py'], {}),
    # A SCRIPT NO GROUP DISPATCHES PRODUCES NO ROW, AND NO ROW READS LIKE A CLEAN NIGHT. landing_rows.sh was written and
    # declared and reachable by nothing until a group named it, and the only check that would have said so was this one -
    # which nothing ran. wf_lint names it in the same breath as the unreachable scripts it reads, so a push stops here.
    # The ceiling may only fall: a new *_rows.sh reds until a group in qa-multi.yml dispatches it, and the count prints at
    # zero as well, because a line that appears only when it is non-zero makes its own absence the signal.
    ('group coverage', [PY, 'tools/qa/group_coverage_check.py',
                        '--baseline', 'tools/qa/group_coverage_baseline.txt'], {}),
    # THE SAME SHAPE ONE LEVEL UP, AND THE THIRD TIME IT APPEARED IN ONE DAY: unassigned_reads_check.py was in the tree,
    # returned 1 on this stack, and was in no gate list - so the push that would have stopped on it did not run it. A script
    # nobody dispatches produces no row; a checker nobody gates produces no verdict, and reads as one that is there.
    ('gate coverage', [PY, 'tools/qa/gate_coverage_check.py',
                       '--baseline', 'tools/qa/gate_coverage_baseline.txt'], {}),
    ('command coverage', [PY, 'tools/qa/cmd_coverage_check.py',
                          '--baseline', 'tools/qa/cmd_coverage_baseline.txt'], {}),
    ('palette targets', [PY, 'tools/qa/palcmd_check.py',
                         '--baseline', 'tools/qa/palcmd_baseline.txt'], {}),
    # A REVIEW-BY DATE THAT HAS ALREADY PASSED. Twice in one night the gate went red on a tree nobody touched, because a
    # file's dates expired together: node_reader_baseline.txt's fifty on one day, and the conversions GAPS' own expired
    # on 2026-12-22 inside converter_tests.py --self-check, which no gate runs. It reports the dates GROUPED, because
    # the defect is the cliff and not the individual date. REPORT-ONLY (exit 0 with hits): the dates it finds are
    # existing debt and each one is a decision to renew or to do the work.
    ('review dates', [PY, 'tools/qa/review_date_check.py'], {}),
    ('review dates self-test', [PY, 'tools/qa/review_date_check.py', '--self-test'], {}),
    # THE CHECKS THE GATE'S OWN DOCUMENT CITES AND THE GATE DID NOT RUN. A document citing a check the gate never
    # runs is not weak evidence, it is a citation that is currently unsupported - and sixteen of these twenty are cited
    # by GATE.md itself. Each passes on the tree this lands on, so a red after this is that check's invocation and not
    # a reason to undo the batch.
    #
    # REGISTERING IS NOT THE END OF IT. That a check passes says nothing about whether it can fail: the can-it-fail pass
    # over these twenty is its own work, and a registered check that cannot fail is at least a red we can see rather
    # than a green we cannot. The eight unregistered checks that no document cites are left out on purpose - they are
    # spare parts and there is no claim to make true.
    ('allowance entry check', [PY, 'tools/qa/allowance_entry_check.py'], {}),
    ('anr setup check', [PY, 'tools/qa/anr_setup_check.py'], {}),
    # THE QUOTED-ADB RULE LIVES IN adb_shape_check.py, and this entry named a file that was never in a commit: the patch
    # that added these two lines carried only the lines, so main referenced tools/qa/adb_argv_check.py while the tree did
    # not have it - a subject that could never pass. A second checker for one shape is the population-by-shape defect the
    # adb_shape_check commit names, so the rule stays there and these two lines go.
    ('cell form check', [PY, 'tools/qa/cell_form_check.py'], {}),
    ('control legs check', [PY, 'tools/qa/control_legs_check.py'], {}),
    ('control matrix', [PY, 'tools/qa/control_matrix.py'], {}),
    ('dump anchor lint', [PY, 'tools/qa/dump_anchor_lint.py'], {}),
    ('emitter shadow check', [PY, 'tools/qa/emitter_shadow_check.py'], {}),
    ('first of many check', [PY, 'tools/qa/first_of_many_check.py'], {}),
    ('fresh def lint', [PY, 'tools/qa/fresh_def_lint.py'], {}),
    # THE BASELINE IS PASSED HERE TOO. This subject and the one below run the same check, so they must read the same
    # file: with the check bare here and --baseline there, a classified entry redded this subject while the other was
    # green. The baseline is empty today and the rule outlives the entry that exposed it.
    ('helper defs check', [PY, 'tools/qa/helper_defs_check.py', '--baseline', 'tools/qa/helper_defs_baseline.txt'], {}),
    # THE OTHER HALF OF THE SAME QUESTION, AND THE REASON IT BELONGS BESIDE IT RATHER THAN ONLY IN A WORKFLOW. helper defs
    # says whether a call has any definition in scope; this says whether the body it runs is still the body the
    # fingerprint recorded. A consolidation that hands a call site a different helper is invisible to the first and is
    # exactly what a libs split risks, so the host set carries it and a local pass cannot disagree with the workflow about
    # which question is being asked. About twenty seconds over the whole tree; the body read is what to memoise if that
    # ever matters.
    # A ROW A WORKFLOW DISPATCHES AND THE GATE DOES NOT READ IS A RED NOBODY SEES. Measured on 2026-12-25: 39 scripts are
    # named by a workflow and 15 have a gate entry, so the difference between "runs" and "is read" was 29 row scripts and
    # nothing said so. The baseline names each one; this subject reds when a new one appears unnamed or a named one stops
    # being dispatched, so the list can only shrink.
    ('dispatched rows check', [PY, 'tools/qa/dispatched_rows_check.py'], {}),
    ('helper body drift', [PY, 'tools/qa/helper_body_drift.py', '--fingerprint',
                           'tools/qa/helper_body_baseline.jsonl', '--allow',
                           'tools/qa/helper_body_drift_allow.txt'], {}),
    # THE GATE IS HOST-ONLY AND NEVER COMPILES KOTLIN, which is how a tree that does not build passed every subject
    # on 25 Dec. This is the host-side reading that fails first: a call qualified by a class name for a member that
    # class does not declare while the member exists as a top-level function of the same package.
    ('kotlin qualified call check', [PY, 'tools/qa/kotlin_qualified_call_check.py', '--baseline',
                                      'tools/qa/kotlin_qualified_call_baseline.txt'], {}),
    ('lib entries check', [PY, 'tools/qa/lib_entries_check.py'], {}),
    ('manual guard', [PY, 'tools/qa/manual_guard.py'], {}),
    # A FAILING UNIT TEST HAS TO BE ABLE TO RED THE JOB IT RAN IN. build.yml's unit-test step carries
    # continue-on-error so the census and treatment steps after it still run on a red, and until 2026-12-28 that meant
    # a failing test left the job green with the only record in app/build/test-results, which nobody opens on a green
    # job. junit_verdict.py is the step that decides the job, and this subject is its self-test: a clean suite, a
    # failure, an error, an XML with no testcase, no XML at all, and an unparseable file, each answered the way the
    # step answers. It runs the self-test only - the real verdict needs a suite that has run.
    ('unit test verdict', [PY, 'tools/qa/junit_verdict.py', '--gate'], {}),
    ('palette chord check', [PY, 'tools/qa/palette_chord_check.py'], {}),
    ('palette ids check', [PY, 'tools/qa/palette_ids_check.py'], {}),
    ('palette rows check', [PY, 'tools/qa/palette_rows_check.py'], {}),
    ('palette rows check self-test', [PY, 'tools/qa/palette_rows_check.py', '--self-test'], {}),
    ('palette ids check self-test', [PY, 'tools/qa/palette_ids_check.py', '--self-test'], {}),
    ('plain copies check', [PY, 'tools/qa/plain_copies_check.py'], {}),
    ('row cells check', [PY, 'tools/qa/row_cells_check.py'], {}),
    ('unassigned reads check', [PY, 'tools/qa/unassigned_reads_check.py'], {}),
    ('verdict arg check', [PY, 'tools/qa/verdict_arg_check.py'], {}),
    ('verdict expr check', [PY, 'tools/qa/verdict_expr_check.py'], {}),
    ('window lint', [PY, 'tools/qa/window_lint.py'], {}),
    # A CHECK NOTHING RUNS IS NOT A CHECK. Two lists decide whether this tree is measured - the scripts under tools/qa
    # and the subjects registered here - and nothing compared them: lib_entries_check.py is registered only as its own
    # --self-test, so the "moves N gate entries" rule was enforced by the precommit hook and by nothing the gate runs.
    # REPORT-ONLY (exit 0 with hits): the 62 it finds are existing debt, and the fix is registering or describing, never
    # deleting. subject_rules.txt carries the kinds of file that cannot run here, each with the reason it cannot.
    ('orphan check', [PY, 'tools/qa/orphan_check_check.py'], {}),
    ('orphan check self-test', [PY, 'tools/qa/orphan_check_check.py', '--self-test'], {}),
    # A VERDICT BUILT ON A READING THAT MAY NOT EXIST. The rows copy things off the device with `|| true` and then
    # judge the app by a count taken from the file that was never written; the silent half of that is a PASS on nothing,
    # which is how a failed logcat pull reports "no new ANR". IT GATES NOW, on its baseline: report-only meant it could
    # not red, and a check that cannot red is the family this one belongs to. The debt is the baseline's contents (141
    # sites, each still to be proven by hand); what reds here is a site that is not in it.
    ('verdict reading guard', [PY, 'tools/qa/verdict_reading_guard_check.py'], {}),
    ('verdict reading guard self-test', [PY, 'tools/qa/verdict_reading_guard_check.py', '--self-test'], {}),
    # THE SCREEN READERS ARE PINNED TO REAL DUMPS. Every BIG and ENC row's verdict comes from a reader that parses what the app
    # rendered, so a wording change anywhere reds this check here instead of a device run - the shape the empty status line taught.
    ('reader lint', [PY, 'tools/qa/reader_lint.py'], {}),
    # THE GUARD THE SWEEP LEFT BEHIND. Forty-one private copies of the app-death check carried no guard at all, and the
    # sweep that fixed them is worth only what keeps the next copy from appearing: this reds a private res/resm/resx that
    # omits either half of the library's predicate, and a resn that omits the device guard. Its self-test proves it reds an
    # unguarded copy and a guard without the exemption, which is the shape both failures actually took.
    ('emitter guard check', [PY, 'tools/qa/emitter_guard_check.py'], {}),
    ('emitter guard check self-test', [PY, 'tools/qa/emitter_guard_check.py', '--self-test'], {}),
    ('reader lint self-test', [PY, 'tools/qa/reader_lint.py', '--self-test'], {}),
    ('exec bit self-test', [PY, 'tools/qa/exec_bit_check.py', '--self-test'], {}),
    ('every row script is executable', [PY, 'tools/qa/exec_bit_check.py'], {}),
    ('fixture lint self-test', [PY, 'tools/qa/fixture_lint.py', '--self-test'], {}),
    ('measurement queue self-test', [PY, 'tools/qa/measurement_queue_check.py', '--self-test'], {}),
    ('measurement queue agrees with the tree', [PY, 'tools/qa/measurement_queue_check.py'], {}),
    ('fixture lint', [PY, 'tools/qa/fixture_lint.py', '--check'], {}),
    ('wf_lint self-test', [PY, 'tools/qa/wf_lint.py', '--self-test'], {}),
    # THE ROW GATE, AND THE CHECK THAT KEEPS IT ON EVERY JOB THAT WRITES A LEDGER. A row script exits 0 on a FAIL row
    # by design (exit_gate_lint), so a job with no row gate is green over a red ledger: run 51096543916 called job f16
    # success while its ledger carried four FAIL rows, and 21 ledgers in qa-rows.yml were ungated. The first subject is
    # the gate refusing an artificial FAIL row - a gate nobody has seen refuse is the same class of defect as the guard
    # that stopped being run. The second is the absence made visible: a job that writes a ledger and does not gate on it
    # reds here, so the fix cannot be a batch of steps that the next job quietly does not get.
    ('row gate self-test', [PY, 'tools/qa/row_gate.py', '--self-test'], {}),
    ('row gate wiring', [PY, 'tools/qa/row_gate_wiring_check.py'], {}),
    ('row gate wiring self-test', [PY, 'tools/qa/row_gate_wiring_check.py', '--self-test'], {}),
    # A LEDGER THAT CANNOT NAME ITS BUILD IS THE ABSENCE ONE LEVEL ABOVE THE ROWS. lib/provenance.inc.sh writes the
    # "Tested build:" line and names a missing QA_PRODUCT_SHA as a gap; 62 of the 72 row-emitting scripts never source it,
    # so their ledgers cannot say which apk was on the device. Report-only here (exit 0) because that is existing debt and
    # a red meaning "work in progress" is a red people learn to ignore; --fail is the gate, and flipping it is one word.
    ('provenance gap', [PY, 'tools/qa/provenance_gap_check.py'], {}),
    ('provenance gap self-test', [PY, 'tools/qa/provenance_gap_check.py', '--self-test'], {}),
    # A FIXTURE LEFT IN /sdcard/Download IS A FILE THE NEXT PICKER CAN SELECT. It is where the platform folder picker opens,
    # and a leftover is how a picker returned result=path:primary:Download/kp_saf_split three times while the app opened a
    # project the row had not made. The count does not grow - a push overwrites its own name - so the measurement is
    # presence, not accumulation. Ratchet: the eleven left sit in scripts that install their own EXIT trap.
    ('download fixtures', [PY, 'tools/qa/download_fixture_check.py', '--ratchet', 'tools/qa/download_fixture_ceiling.txt'], {}),
    ('download fixtures self-test', [PY, 'tools/qa/download_fixture_check.py', '--self-test'], {}),
    ('download fixture selftest', bash('bash tools/qa/download_fixture_selftest.sh'), {}),
    # THE OTHER SIDE OF THE SAME GAP, AND THE SIDE THAT CAN GATE. provenance_gap_check reads the row scripts - does each one
    # source the helper that stamps a ledger. This reads the jobs: a job that runs rows on a device must pass QA_PRODUCT_SHA, or
    # its ledger says "product unknown" while the run knew the sha. It is green on the tree it lands on, with no baseline: the
    # device jobs in qa-matrix, qa-release, qa-guest2, capture-features and qa-maestro are fixed in the same patch, which is
    # what makes the rule enforceable rather than another list of debt.
    ('provenance job check', [PY, 'tools/qa/provenance_job_check.py'], {}),
    ('provenance job check self-test', [PY, 'tools/qa/provenance_job_check.py', '--self-test'], {}),
    # THE OTHER HALF OF THE PASTE DEFECT. gate_entry_block.py stops the paste; this reads the entry file on both sides of
    # the commit and reds when a field that is NOT block-owned changed or vanished without the message naming it and a
    # reason - the two losses of 17 Dec (a named gap at 12:55, its review_by at 18:08) would each have redded here. The
    # allow-list is imported from gate_entry_block, so the two cannot drift.
    ('entry preserve', [PY, 'tools/qa/entry_preserve.py', '--base', 'HEAD~1', '--head', 'HEAD'], {}),
    ('entry preserve self-test', [PY, 'tools/qa/entry_preserve.py', '--self-test'], {}),
    # THE OFFLINE HALF OF THE ENTRY CHECK. gate_entry_check --mode pre reads cited runs over the network and takes ~40s, so
    # it cannot be a prepush subject; this cache binds each cited run's ledger and build log to its run id and the sha it
    # was fetched for, and refuses when either disagrees - it never falls back to the network, because a silent fallback
    # recreates the standing manual step. The self-test is the part that runs here; building the cache needs a token.
    ('entry cache self-test', [PY, 'tools/qa/gate_entry_cache.py', '--self-test'], {}),
    # AND THE SUBJECT THE CACHE EXISTS FOR. The self-test above proves the cache can bind; this runs the entry check
    # against the committed cache, which is the thing that was missing from a green 118-subject pass: 14 entries checked
    # offline in seconds, refusing with 2 when the cache is unusable and never reaching for the network.
    # THE CACHE IS BUILT HERE FIRST, BECAUSE THE SUBJECT'S EVIDENCE IS THE CACHE. gate_entry_cache.py --from-entries
    # fetches each cited run's ledger and build log; a build of that tool without the fetch path exits 4 and says
    # SKIPPED-LOCAL, which this subject passes through as a skip rather than a red. When the cache does build, the
    # check runs against it exactly as before, and its refusal (2) is a real red.
    ('entry check cached', bash(
        'python3 tools/qa/gate_entry_cache.py --from-entries --out .entry-cache\n'
        'rc=$?\n'
        'if [ "$rc" = 4 ]; then echo "SKIPPED-LOCAL: the cache cannot be built on this machine, so this subject '
        'measured nothing; the CI job builds it and runs the same check"; exit 4; fi\n'
        '[ "$rc" = 0 ] || exit "$rc"\n'
        'python3 tools/qa/gate_entry_check.py --mode pre --cache .entry-cache'), {'skip_rc': 4}),
    ('exit_gate_lint', [PY, 'tools/qa/exit_gate_lint.py'], {}),
    ('exit_gate_lint self-test', [PY, 'tools/qa/exit_gate_lint.py', '--self-test'], {}),
    ('mutation provenance self-test', [PY, 'tools/qa/mutation_provenance.py', '--self-test'], {}),
    # THE GUARD THAT KEEPS A SWEPT MUTATION OFF origin HAD NO CALLER BUT push.sh, so a direct push walked past it and
    # f199bfcd landed carrying its own refusal. It is a pure tree read over origin/main..HEAD, and it derives the commit
    # that introduced the rule so a whole-branch walk judges only what came after it.
    ('committed mutation', [PY, 'tools/qa/committed_mutation_check.py'], {}),
    ('committed mutation self-test', [PY, 'tools/qa/committed_mutation_check.py', '--self-test'], {}),
    # A GENERATOR MUST NOT READ ITS OWN OUTPUT. The cases run here; the three-pass probe over the real generators is
    # not a sweep label because it copies the tree three times per generator and takes about 8s, which is a gate's cost
    # and not a landing's.
    # A CHECKER WHOSE SUBJECT IS THE WORKFLOWS THEMSELVES BELONGS IN THE JOB A PUSH RUNS. env_reads_check.py asks whether
    # every variable a check reads is mapped where that check runs, which is a question about this file and the workflow
    # that calls it - and it was invoked by nothing, so the answer was never asked on a push. It judges the tree bare: 24
    # workflows read, 0 defects.
    ('every variable a check reads is mapped where it runs', [PY, 'tools/qa/env_reads_check.py'], {}),
    ('generator self-read self-test', [PY, 'tools/qa/generator_selfread_check.py', '--self-test'], {}),
    # THE SAME CHECKER, ASKED THE TREE'S QUESTION. Its self-test proves the checker can be wrong; this proves the tree is
    # right, and without it the entry ran on every push and judged nothing - the shape the census found 23 of. It judges
    # the tree bare (0 problems, 6 notes on this tree) and needs no artifact, so it belongs in the push-triggered host job.
    ('a generator does not read what it generates', [PY, 'tools/qa/generator_selfread_check.py'], {}),
    # A ROW WHOSE EVIDENCE NAMES NOTHING IS A FINDING, and the check that would catch it cannot live in a ledger
    # reader: it needs the run's own archive beside the results.md. The cases run here so the tool is guarded in
    # every sweep; the population runs where an archive is in hand (--archive, repeatable).
    ('evidence token self-test', [PY, 'tools/qa/evidence_token_check.py', '--self-test'], {}),
    # R09's byte predicates: a replace that rewrites line endings, adds a byte, or writes a file it matched nothing
    # in must all be caught by the two checks replace_bytes_rows.sh judges with. Device-free by construction.
    ('replace bytes self-test', bash('bash tools/qa/replace_bytes_selftest.sh'), {}),
    ('verdict table self-test', bash('bash tools/qa/verdict_selftest.sh'), {}),
    # THE AGGREGATE'S MEMBER ROW IS THE ONE PLACE A SHORT LEDGER REACHES THE TABLE, and until kp-153 its verdict
    # printed in a section below the row it was about. The row-level property has its own test now: it runs the
    # real block against fixture ledgers, and it is red on the block that preceded kp-153.
    ('aggregate table self-test', bash('bash tools/qa/table_selftest.sh'), {}),
    # THE FOREGROUND PROBE IS WHAT EVERY ROW THAT WAITS FOR THE APP STANDS ON, and until now it had no test of its own: the
    # library was written to stop a failed dump handing back the previous screen, and the only thing that proved it was
    # r16_rows.sh's picker row on a device. The two properties are device-free - a fake adb answers both - and the SABOTAGE
    # line proves the refusing cases can fail, so this row is a check rather than a ceremony.
    ('foreground probe self-test', bash('bash tools/qa/fgsnap_selftest.sh\nSABOTAGE=1 bash tools/qa/fgsnap_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    # THE WELCOME ROW'S SIX SWALLOWED READS, which could ship green: `${WEL0:-0}` turned a grep exit 2 into "no Welcome
    # node" and the row then judged the product with it. The reads and the branch that judges them are a library now, and
    # this drives it against fixtures with no device - a dump after a chord that closed the page, one after a chord that
    # did not, a control that saw a close it never caused, and the case the defect lived in: a file that exists, is not
    # empty, and cannot be read. SABOTAGE puts the default back and the two read cases must red, which is what makes this
    # a check rather than a ceremony.
    ('the welcome row names a read that failed', bash('bash tools/qa/ux1_welcome_selftest.sh\nSABOTAGE=1 bash tools/qa/ux1_welcome_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    # A GUARD THAT EXISTS AND RUNS NOWHERE IS THE DEFECT IT GUARDS AGAINST. tools/qa/skipaf_call_selftest.sh reds when a
    # skipaf call is commented out or deleted, and it needs no device; but this registry is an explicit list, so a selftest
    # that nobody adds a line for is invisible to the host gate - wf_lint said exactly that on the branch that added it
    # ("nothing invokes it ... no push-triggered job names it"). This line is the landing partner for that file: the two go
    # in together, and neither is worth anything alone. SABOTAGE inverts the reader, so the entry proves the check can
    # fail as well as pass.
    ('skipaf call self-test', bash('bash tools/qa/skipaf_call_selftest.sh\nSABOTAGE=1 bash tools/qa/skipaf_call_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    # THE BRACKET PREDICATE, WHICH WAS A CHECKER NO PUSH-TRIGGERED JOB JUDGED. judging_baseline.txt carried it as "no
    # push-triggered job names it", so its self-test could have been red for months and stopped nothing - and on 40c050b9
    # it WAS red, at the full gate's sabotage walk, for a reason that was not about the predicate at all (it asked for a
    # device it does not need). It runs here, on the host, with no adb: 28 cases over the logcat shapes f18_verdict reads.
    ('bracket predicate self-test', bash('bash tools/qa/bracket_selftest.sh'), {}),
    # THE AGGREGATE'S OTHER VERDICT: host_all.py is inside the gate graph now, and being in the graph is not deciding.
    # This runs the real aggregate block with the host result as its only variable, so a gate that ignored it would red
    # here on every push instead of on the run that happens to have a broken host check.
    ('host-checks verdict self-test', bash('bash tools/qa/host_gate_selftest.sh'), {}),
    # THE TYPING HELPER'S FOUR WORLDS, on a fake fixture instead of a device. `adb shell input text` loses characters under
    # a full gate (184 of 200 in caret's F08-RUN, the leading e of pty's PTY0b), so the helper that separates "arrived" from
    # "partly arrived" has to be able to go both ways; its self-test drives arrival, arrival-on-the-third-pass, never, a
    # partial delivery that must not be doubled, foreign text it must not type into, and a reading still moving between the
    # two reads of a pass.
    ('typing helper self-test', bash('bash tools/qa/type_verified_selftest.sh'), {}),
    # THE THREE ANSWERS OF pick_one. A refusal shared its code with "the list could not be read", so a row that found two
    # APKs and a row whose listing failed arrived as the same number. The refusing case is the two-candidate call and the
    # SABOTAGE arm puts the old shared code back, which must make the self-test fail.
    ('pick one self-test', bash('bash tools/qa/lib/pick_selftest.sh\nSABOTAGE=1 bash tools/qa/lib/pick_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    # THE DUMP ABSTENTION. A row whose screen read failed must abstain, and the emitter is what makes it: the refusing case is
    # the same row with the branch switched off, which writes FAIL - the false FAIL this guard exists to prevent.
    ('dump abstain self-test', bash('bash tools/qa/lib/dump_abstain_selftest.sh'), {}),
    ('a script asks for the file instead of shadowing dump()', bash('bash tools/qa/lib/dump_source_selftest.sh'), {}),
    ('a picker stuck where it cannot grant says so', bash('bash tools/qa/lib/openfile_restricted_selftest.sh'), {}),
    # THE WELCOME GUARD'S THIRD ANSWER. welcome_marker used to return 1 both for "no Welcome tab" and for "the dump was
    # never written", and r12's WELCOME-TAB turned the second into a PASS. The refusing case is the unread dump, and the
    # SABOTAGE arm proves it can go red: with SABOTAGE=1 the guard answers 1 again and the self-test must fail.
    ('welcome guard self-test', bash('bash tools/qa/lib/welcome_selftest.sh\nSABOTAGE=1 bash tools/qa/lib/welcome_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    # A DUMP IS ONE LINE. An anchored pattern (^...$) against it can never match on any screen, and the branch it guards
    # simply never runs - which looks exactly like a branch nobody needed. The lint reds on a new one and on a baseline
    # entry that stopped applying, so the list of known ones can only shrink.
    ('dump anchors', bash('python3 tools/qa/dump_anchor_lint.py --self-test && python3 tools/qa/dump_anchor_lint.py'), {}),
    # A DASH IS NOT A CITATION. The evidence cell is the row's only claim to have measured something, so an empty one
    # or a bare "-" is the row saying it has nothing, in the column that exists to say what it has.
    ('evidence cells', bash('python3 tools/qa/evidence_cell_lint.py --self-test && python3 tools/qa/evidence_cell_lint.py'), {}),
    # A PLAIN-LIST CELL CAN NAME AN ID NO READER CAN CLAIM. step_map reads a list through ID_RE, which requires a
    # hyphen, so DBG4, TT0 and a range like DBG0-DBG2 are ids the row carries and the reader cannot see. The check
    # names the token and never claims it: the fix is a clause, and that belongs to the row's owner.
    ('cell form', bash('python3 tools/qa/cell_form_check.py --self-test && python3 tools/qa/cell_form_check.py'), {}),
    # A SELF-TEST MAY NOT WRITE THE FILE IT IS JUDGED AGAINST. cell_form_check's first self-test truncated the real
    # baseline to prove an empty one lists nothing - it passed, and it erased the list it should have been red
    # against. This runs every checker that has a baseline with every baseline file hashed before and after.
    ('baseline writes', bash('python3 tools/qa/baseline_write_check.py --self-test && python3 tools/qa/baseline_write_check.py'), {}),
    # A WINDOW IS WHAT MAKES A CRASH READING ABOUT THIS ROW. The capture grows all run, so an unwindowed read reports a
    # later row's crash as this one's. Second rule: a node parse that stops at a '>' inside an attribute.
    ('evidence windows', bash('python3 tools/qa/window_lint.py --self-test && python3 tools/qa/window_lint.py'), {}),
    # A PRODUCT FILENAME IN AN EVIDENCE CELL IS A ROW THAT REFUSES ITSELF. The emitter requires every *.json/*.txt
    # token in a cell to be a file this run wrote, so a cell naming settings.json turns a correct measurement into
    # NO-SIGNAL (PTY12-SETTINGS, 2026-12-19). The population is the names the product's own sources carry.
    ('evidence product names', bash('python3 tools/qa/evidence_product_name_lint.py --self-test && python3 tools/qa/evidence_product_name_lint.py'), {}),
    # THE ENCLOSING-NODE READER IS A CASE BEFORE IT IS A CONVERSION. It answers a box the palette-band row measures
    # with, and its empty answers are the ones a row must name rather than read as zeroes.
    ('enclosing node reader', bash('bash tools/qa/text_attrs_selftest.sh'), {}),
    # THE CEILING THIS CHECK WAS WRITTEN FOR WAS NEVER READ. row_ids_dynamic.py takes the tree as its first argument and the
    # baseline as a flag; nothing in the tree supplied either, so it printed a duplicate count on every run with nothing
    # moderating it and its baseline file (added with it on 2026-12-28) was named by no script and no workflow. First bounded
    # run on 2026-12-29: 2 same-kind duplicates and 52 unresolved, exactly the baseline's dup=2 unresolved=52 - so nothing
    # accumulated unwatched, and the two duplicates are the F08-RUN and R06-TERMINAL if/elif chains the file already explains.
    # A BASELINE FILE A CHECK OPENS, NOT ONE WHOSE NAME CONTAINS THE WORD. wf_lint refused this script on the commit that
    # added it - "no push-triggered job names it" - and the answer is an entry, not a judging_baseline line: an exemption
    # written for a check nothing runs is the same shape as an empty baseline. It fails on an orphan and says which repair
    # applies; a shared count is reported and not fatal, because all five shared files were read and each has one subject.
    ('baseline owner check', [PY, 'tools/qa/baseline_owner_check.py', '--strict'], {}),
    ('row ids dynamic (ceiling)', [PY, 'tools/qa/row_ids_dynamic.py', 'tools/qa', '--baseline',
                                   'tools/qa/row_ids_dynamic_baseline.txt'], {}),
    ('row ids self-test', bash('bash -c "python3 tools/qa/row_ids_check.py --self-test"'), {}),
    ('row sweep self-test', bash('bash tools/qa/row_sweep_selftest.sh\nSABOTAGE=1 bash tools/qa/row_sweep_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    # A SELFTEST WITH NOWHERE TO WRITE MUST SAY SO, NOT JUDGE THE SUBJECT. MKTEMP_SABOTAGE forces the temp dir to be
    # unavailable, and the run has to exit 2 naming the environment - a red here means it judged three cases instead.
    ('a selftest with nowhere to write names the environment', bash('MKTEMP_SABOTAGE=1 bash tools/qa/text_attrs_selftest.sh'), {'expect_fail': True}),
    # A PAUSED BATCH BECOMES PERMANENT. The plain res/resn/resm copies were left to a deletion batch, the batch stopped, and
    # the count stood at 112 pairs in 64 files. The list is on a budget now and this is the reader that makes the budget and
    # its date decide something, the way the node-parse ratchet does.
    ('plain emitter copies on a budget',
     bash('python3 tools/qa/plain_copies_check.py --self-test && python3 tools/qa/plain_copies_check.py --check'), {}),
    # THE FOLDER GRANT READS THE PATH THE PICKER RETURNED, and this row is the case that shows it can refuse one: the
    # device's own answer on 2026-12-26 (kp_saf_split granted on a run that meant kpproj) is a case here, and
    # SABOTAGE=1 reds it. lib/saf_folder.inc.sh is openfile.inc.sh's contract for a folder.
    ('saf folder read-back', bash('bash tools/qa/saf_folder_selftest.sh'), {}),
    # THE STATUS LINE CARRIES THE LANGUAGE; status() CARRIES ONLY THE POSITION. Four guards in completion_ime_rows.sh matched
    # `*Python*Ln*` against a string that is only "Ln 1, Col 1", which made every one of them take its failure branch on a
    # screen where the document was open. This row drives the four answers apart and reds under SABOTAGE=1.
    ('the status line names its language', bash('bash tools/qa/doc_sts_selftest.sh'), {}),
    # A ROW'S CELLS ARE PIPE-DELIMITED AND BOTH READERS SPLIT ON PIPES. Every writer of every gate member is fed a
    # cell with a pipe and a cell with a newline, and the pre-patch writer is fed the same two as a control.
    ('row cells stay in their columns', bash('bash tools/qa/row_cells_selftest.sh'), {}),
    # A ROW THAT COULD NOT REACH ITS SUBJECT IS ONE SHAPE WITH THE CALLER'S OWN SENTENCE. This fixture drives the four callers'
    # bodies as they are written in their own files, so a caller that drifts back to an inline row fails here rather than in
    # a run. It is wired because nothing invoked it: wf_lint reported it as unreachable from 2bb978a2 until this line.
    ('the precondition row is one shape', bash('bash tools/qa/row_precondition_selftest.sh'), {}),
    ('a precondition row that cites what the run never wrote says so', bash('bash tools/qa/lib/precondition_evidence_selftest.sh'), {}),
    ('a resn row that cites what the run never wrote says so', bash('bash tools/qa/lib/resn_evidence_selftest.sh'), {}),
    ('the input watch is transparent and narrow', bash('bash tools/qa/input_checked_selftest.sh'), {}),
    # A CHECK THAT JUDGES THIS TREE FROM ONE DIRECTORY HAS NOT SAID WHAT THIS TREE CONTAINS. Four checks took every
    # path as relative to the caller's directory, so from tools/qa - where every other self-test in that directory is
    # run from - they scanned nothing and printed a clean sentence with exit status 0, and from anywhere else they
    # judged whatever tree the caller stood in. The world asks the same question from the root and from a directory
    # with nothing to do with the tree, requires the same sentence and the same exit status, and requires an empty
    # population to say so differently from a clean one.
    ('checks find their tree from any directory', bash('bash tools/qa/check_root_selftest.sh'), {}),
    # A REGENERATION MUST NOT BLESS A ROW NOBODY PUT ON THE MAP. The rule has a red direction of its own: --emit refuses
    # a new unlisted id unless --accept-unlisted names it, which is how kp-154 and kp-158 slipped two past a line that
    # printed the defect on every regeneration.
    ('matrix counts self-test', [PY, 'tools/qa/matrix_counts.py', '--self-test'], {}),
    ('doc and row check', [PY, 'tools/qa/doc_rows_check.py', '--doc', 'tools/qa/QA_MATRIX.md',
                           '--scripts', 'tools/qa', '--direction', 'both'], {}),
    ('matrix counts', [PY, 'tools/qa/matrix_counts.py', '--check'], {}),
    # A KEYCODE WRITTEN AS A NUMBER IS A KEY NOBODY CAN NAME, and a wrong one does not fail: lsp_rename_cross_rows.sh sent
    # Ctrl+46 for Ctrl+G (KEYCODE_G is 35), the chord opened nothing, the "3" meant for a go-to-line field went into the
    # buffer, and four runs reported a verdict about a rename nobody had asked for. tree_rows.sh sent Ctrl+X under a
    # comment that said Ctrl+V, so its paste row measured a cut. This compares a chord's numeric argument with Android's
    # table by name, refuses a new bare literal, and reads a `*)` arm that is not the last arm of its case block - the
    # shape that made a caret assertion I wrote unable to fire.
    ('keycode check', [PY, 'tools/qa/keycode_check.py'], {}),
    # THE MAP AND THE CALL SITES HAVE TO AGREE, IN BOTH DIRECTIONS. 979baa7b gave keycode_of home, left and right;
    # a0bd6f6a rewrote the same function to add shift and ctrl and dropped those three arms, and every check stayed
    # green until a row pressed Right, adb received an empty word, exited 255 and the leg refused before any cell ran.
    # A map that loses a name reds nothing on its own. This compares the names call sites pass against the names the
    # map answers - by asking keycode_of itself rather than re-implementing its arms - prints the reverse direction,
    # and reds any file that declares a private declare -A K unless keymap_set_exemptions.txt names it with a reason.
    # RED AT THIS COMMIT BY DESIGN: 38 private maps remain, and their conversions are their own patches.
    ('keymap set check', [PY, 'tools/qa/keymap_set_check.py'], {}),
    ('keymap decisions', [PY, 'tools/qa/keymap_decisions_check.py'], {}),
    ('keymap decisions self-test', [PY, 'tools/qa/keymap_decisions_check.py', '--self-test'], {}),
    # EVERY COMMAND WITH NO DEFAULT CHORD HAS A PALETTE ENTRY THAT RUNS IT, and the table a device row types from is
    # generated from the two lists rather than written by hand. The generator refuses by name when a command has neither
    # a chord nor an entry, when a label two entries share would make a typed label ambiguous, and when a declared line
    # names a command that is gone.
    ('palette reach generator self-test', [PY, 'tools/qa/gen_palette_reach.py', '--selftest'], {}),
    ('keymap set check self-test', [PY, 'tools/qa/keymap_set_check.py', '--selftest'], {}),
    # A PATCH CUT ON AN UNLANDED BASE IS NOT A PATCH, IT IS A DEPENDENCY NOBODY WROTE DOWN. Four patches tonight were cut
    # on a tree carrying a commit main did not have; each applied cleanly where it was cut and failed at someone else's
    # desk, and the failure was invisible until it reached another person. The base is not remembered, it is read from
    # format-patch's own From line, and an unlanded base is refused unless the message declares it.
    ('patch base check self-test', [PY, 'tools/qa/patch_base_check.py', '--self-test'], {}),
    # THE BAR'S READER IS CHECKED HERE BECAUSE NOTHING ELSE RUNS IT: progress.py computes the number the user reads, and
    # its self-test is the only thing that proves it can refuse a clause, a control, an unmeasured row and a weightless
    # step rather than printing a total that looks right.
    ('progress self-test', [PY, 'tools/progress.py', '--self-test'], {}),
    # A NEW ROW MUST DECLARE A STEP. The rows no step evidences are a baseline, not a licence: this reds and names an id
    # that arrived unclaimed, so the count cannot grow one row at a time under totals that look unchanged.
    # A MUTATION RUNNER NOBODY TESTS IS A TOOL THAT WILL ROT. The rule form exists because a line-keyed patch had to be
    # re-cut three times in one night; its self-test drives apply, the root, the no-match refusal and restore in a
    # throwaway git tree, so the runner cannot start lying about what it changed.
    ('rule mutation rules', [PY, 'tools/qa/rule_mutation.py', '--check'], {}),
    # A GREP WHOSE STRING IS A PREFIX OF A LONGER ONE THE TREE DISTINGUISHES. ts_settings_popup.sh counted its Esc
    # evidence with `grep -c 'popup-hide'`, and popup-hide-notshowing is a line saying the popup was never open - so the
    # row could pass without the popup ever closing. The known sites are recorded in grep_prefix_baseline.txt with the
    # date and the reason; a NEW one reds here, named rather than counted, and the baseline may only shrink.
    ('a grep whose string prefixes a longer one', [PY, 'tools/qa/grep_prefix_check.py', '--check'], {}),
    # A READ WHOSE STATUS WAS DROPPED AND WHICH REACHES A VERDICT. A failed read becomes "nothing found", which is a
    # product fact the row never observed; `${X:-0}` on top of one asserts the answer is zero. The known sites are
    # recorded in swallowed_read_check_baseline.txt with the date and the reason, a NEW one reds here named rather than
    # counted, and the baseline may only shrink.
    ('a dropped read reaching a verdict', [PY, 'tools/qa/swallowed_read_check.py', '--check'], {}),
    # THE SAME SHAPE, COUNTED BY A SECOND READER, ON THE NINE SITES IT WAS BUILT FROM. read_swallow_check.py was
    # written 2026-12-28 for the F14-RENAME-CROSS family, where nine reads of lsp_rename_cross_rows.sh took a dropped
    # status and decided a rename cell - the cell passed on a number the row never measured. All nine are fixed
    # (d677fc14, 70981e97, 6b69dcaf), and read_swallow_check_baseline.txt is EMPTY, which is a different shape from the
    # baselines beside it: it records what was PAID, not what is tolerated, so a line appearing in it again is a
    # regression rather than a budget. The entry is scoped with --only to the file that baseline was built for, because
    # that is what the ratchet can say something true about: run over the whole suite it reports 69 sites today, a wider
    # population than swallowed_read_check.py's 7 and not this baseline's subject. Widening this entry means paying those
    # 69 first, one at a time, the same as any other read.
    ('a read whose exit is swallowed, in the rename rows it was built from',
     [PY, 'tools/qa/read_swallow_check.py', '--only', 'lsp_rename_cross_rows.sh'], {}),
    # FIFTEEN STALE GATE ENTRIES, AND NOTHING ON A PUSH SAID SO. entry_fields_check compares the script_sha256 each
    # entry records against the script on the tree. Its bare mode - the one that compares - ran in exactly one place,
    # .github/workflows/qa-full-gate.yml, and that workflow is workflow_dispatch only, so it ran when a person started
    # the full gate by hand and at no other time. Fifteen entries accumulated across 5 to 49 commits per script.
    # THE BARE MODE IS A RATCHET AND NOT A FAILING CHECK: the baseline file is the ceiling, fifteen today and only
    # going down, so a push prints "15 entry(ies) stale (baseline 15)" and passes, and a sixteenth fails it. Paying one
    # down is re-certifying it on a device round and dropping its line in the same commit; re-recording stays in the
    # full gate's post job, because re-recording on every push rewrites a generated document on every push.
    ('entry fields stale', [PY, 'tools/qa/entry_fields_check.py'], {}),
    ('rule mutation self-test', [PY, 'tools/qa/rule_mutation.py', '--self-test'], {}),
    ('step declarations', [PY, 'tools/qa/step_map.py', '--check'], {}),
    # THE READER THAT DECIDES TERM-EXPLICIT WAS INLINE IN A ROW SCRIPT, so its only test was a device run - and it read an
    # empty dump as a product red. It is a file with a self-test now, and this is what runs that test.
    ('notice verdict reader', [PY, 'tools/qa/lib/notice_verdict.py', '--self-test'], {}),
    ('list row index reader', [PY, 'tools/qa/lib/list_row_index.py', '--self-test'], {}),
    ('focus bound', bash('python3 tools/qa/focus_bound_check.py --self-test && python3 tools/qa/focus_bound_check.py'), {}),
    ('doc citations', bash('python3 tools/qa/doc_citations.py --self-test && python3 tools/qa/doc_citations.py'), {}),
    ('control leg subjects', bash('python3 tools/qa/control_legs_check.py --self-test && python3 tools/qa/control_legs_check.py'), {}),
    # A MUTATION THAT LEAVES ITS OWN CLAIM ALIVE. The re-cut comparison runs against the previous patch and can only catch a
    # flip that was LOST; this one applies the patch and compares against the TREE, which is the only way to catch a line
    # the patch never covered. logtag-off had drifted to 24 uncovered tagged log lines - every picker line among them, and
    # the rows that read them are among the newest - while every re-cut of it came back clean. Neither comparison is a
    # control alone.
    ('mutation coverage', bash('python3 tools/qa/mutation_coverage_check.py --self-test && python3 tools/qa/mutation_coverage_check.py'), {}),
    # SIX SELF-TESTS OF CODE THAT DOES RUN, AND NOTHING RAN THEM. Each subject is live - doc_rows_check.py is checked in
    # this table, menubar_seen.py runs inside qa_touch.sh, sel_band.py inside rt_mc_decide.sh, f19_pair.inc.sh inside
    # run_f01_f22.sh - and each of these tests was in no CHECKS list and no workflow, so a change to the subject could
    # break its test and nobody would hear it. All six pass on 1a7dfb4 as they stand (36, 10, 10, 4, 25 checks and 13
    # tests, 0 failed), so wiring them adds six green rows and no known red.
    ('doc rows check self-test', bash('bash tools/qa/doc_rows_check_selftest.sh'), {}),
    # THE COST OF THE DOCUMENT EMITTERS IS A CHECK, NOT A COURTESY. Index emission went 0.74s -> 19.84s in one
    # change and nothing in the host set had an opinion about it; the ratchet reds at 3x the last accepted
    # duration, which would have caught that on the first run after it landed.
    ('emit cost ratchet', bash('python3 tools/qa/emit_cost_check.py --check'), {}),
    ('emit cost ratchet self-test', bash('python3 tools/qa/emit_cost_check.py --self-test'), {}),
    ('menu bar geometry self-test', bash('bash tools/qa/menubar_seen_selftest.sh'), {}),
    ('status band colour self-test', bash('bash tools/qa/sel_band_selftest.sh'), {}),
    ('F19 dump-failure row self-test', bash('bash tools/qa/f19_dumpfail_selftest.sh'), {}),
    # A ROW THAT COULD NOT SEE THE SCREEN BLAMED THE SCREEN. F06b's two grid rows printed "no terminal text was readable to
    # measure" for four different states, including a dump that never happened - and before this migration the dump was the
    # old copied line, which left the PREVIOUS screen in the artifact, so a failed dump could hand GRID a stale frame with a
    # terminal box in it and the row could PASS on a screen taken before the command it tests. The self-test drives the
    # shipped function with each state and requires the dump's own words in the row text.
    ('F06b grid-reason row self-test', bash('bash tools/qa/f06b_grid_why_selftest.sh'), {}),
    ('sabotage reds the F06b grid-reason self-test', bash(
        'if SABOTAGE=1 bash tools/qa/f06b_grid_why_selftest.sh >/tmp/f06b_grid.sab.log 2>&1; then\n'
        '  cat /tmp/f06b_grid.sab.log\n'
        '  echo "::error title=f06b_grid_why_selftest: SABOTAGE=1 exited 0::one sentence for four states, one of them an unread screen, must red this self-test"\n'
        '  exit 1\n'
        'fi'), {}),
    ('environment precondition self-test', bash('bash tools/qa/env_precondition_selftest.sh'), {}),
    # A QUOTED ADB IS A PROGRAM NAME WITH A SPACE IN IT. device_select.inc.sh exports ADB="adb -s <serial>", so the boot
    # read in env_precondition.inc.sh asked the shell for "adb -s emulator-5554" and got exit 127: folder_open_rows.sh
    # on cbdf32f0 wrote thirteen rows as "not run" over a device that was up. The case that reads a two-word ADB is on
    # its own line so a green names the shape it measured, and SABOTAGE=1 reds it.
    ('a two-word ADB is a command and its arguments, not a program name', bash('bash tools/qa/adb_argv_selftest.sh'), {}),
    # THE TRAP THE FIX LEAVES BEHIND: a script that decides ADB after device_select_require has decided it throws the
    # serial away and measures whichever device adb picks, and no row can see that. Twelve scripts assign ADB above the
    # call today (dead, the helper overwrites it) and none below it - the check names the order that breaks.
    ('an ADB assigned after the device helper call', [PY, 'tools/qa/adb_shape_check.py'], {}),
    ('an ADB assigned after the device helper call self-test', [PY, 'tools/qa/adb_shape_check.py', '--self-test'], {}),
    # THE SITES THE DEVICE SELECTION CANNOT NAME, AND THE ONE SHAPE THAT IS A DEFECT. A bare adb runs the adb on PATH and
    # works, so the count is a ratchet: 3041 over 119 scripts, falling a file at a time as each is touched for another
    # reason. A quoted "$ADB" is not counted down - it is a finding on its own, because the shell looks for a program
    # whose name holds the serial, which wrote thirteen rows as "not run" on 2026-12-26. It is 0 today.
    ('adb sites', [PY, 'tools/qa/adb_shape_check.py', '--ratchet', 'tools/qa/adb_sites_ceiling.txt'], {}),


    ('R03 tab assertion self-test', [PY, 'tools/qa/r03_tab_assert_test.py'], {}),
    # THE DBG1 PREDICATE IS THE WHOLE ROW, AND NOTHING RAN ITS TEST. debug_rows.sh asks one question - did the step key
    # reach pdb - and the answer comes from a marker test that has to tell three states apart. This proves all three
    # against a real pdb with no device, and it was in no list and no workflow: the same hole the six self-tests above
    # were in. It passes as it stands, so wiring it adds a green row and no known red.
    ('debug row selftest', bash('bash tools/qa/debug_row_selftest.sh'), {}),
    ('ROW_INDEX is fresh', bash('bash tools/qa/index_stage.sh --check'), {}),
    ('dump helper self-test', bash('bash tools/qa/dump_selftest.sh'), {}),
    ('picker walk self-test', [PY, 'tools/qa/picker_selftest.py'], {}),
    # Two scripts the unreachable baseline listed: term_text_selftest.sh is hermetic (no emulator, no APK), and cell() in
    # lib_cell.sh is the one table-cell sanitiser diff_frames.sh and preview_scale.sh source. A pipe in evidence must
    # come out as a slash, or a strict reader sees a short row; the second assertion goes red on a cell() that stops
    # replacing it.
    # The terminal's two newer verdict sets: touch scrolling and job control. Both are hermetic - they source the
    # predicate libs and run no emulator - and both were in no list and no workflow until wf_lint said so, which is the
    # same hole the four above were in.
    ('terminal-scroll verdict self-test', bash('bash tools/qa/term_scroll_selftest.sh'), {}),
    ('terminal-job-control verdict self-test', bash('bash tools/qa/term_jobs_selftest.sh'), {}),
    ('terminal-applet verdict self-test', bash('bash tools/qa/term_applets_selftest.sh'), {}),
    ('terminal-text verdict self-test', bash('bash tools/qa/term_text_selftest.sh'), {}),
    # THE ROOT SWITCH'S WAIT, AND THE ANCHOR IT NAMES. TSW-AFTER typed as soon as a prompt was on screen; after a root
    # switch that prompt is the old shell's, so the row read an echo with no output and reported a product failure on a
    # build where the product was right. The anchor was proven once by a harness outside the tree - the hole this closes.
    ('root switch waits for the new shell', bash(
        'bash tools/qa/tsw_selftest.sh\n'
        'SABOTAGE=1 bash tools/qa/tsw_selftest.sh >/dev/null 2>&1 && exit 1 || true'), {}),
    ('table cell sanitiser', bash('. tools/qa/lib_cell.sh; [ "$(cell "a|b|c")" = "a/b/c" ] && [ "$(cell "no pipe")" = "no pipe" ]'), {}),
    ('dump probe plan', bash('bash tools/qa/dump_probe.sh --plan'), {}),
    ('precommit and push helpers refuse what they should', bash(
        'bash -n tools/qa/precommit_branch.sh\n'
        'bash -n tools/qa/push_sha.sh\n'
        'bash tools/qa/precommit_branch.sh "$(git rev-parse --abbrev-ref HEAD)" tools/qa/push_sha.sh "REFUSED"\n'
        'if bash tools/qa/push_sha.sh https://invalid.example.invalid main 0000000000000000000000000000000000000000; then\n'
        '  echo "push_sha.sh accepted a sha that is not HEAD"; exit 1\n'
        'fi'), {}),
    # THE SCRIPT THAT LANDS EVERY PATCH WAS THE ONE NOTHING RAN. apply_patch.sh came in on 8eeddd9 and wf_lint called it
    # unreachable: no workflow names it, no matrix entry does, and only a host check naming it can make it invoked. It is
    # the gate that keeps generated files generated - it drops the hunks that only touch a generated region, regenerates
    # every generated file from the tree it just patched, and rolls the whole landing back on a red - so a break in it
    # would be found by the next patch that failed to land, at the moment a landing is most expensive. It runs here
    # instead, in a throwaway repo, against the refusals it exists to make: a self-declared generated file it has no
    # generator for, a patch that does not apply, and a dirty tree. Each one must refuse, say why, and leave the tree
    # untouched. The last two assertions are the control: a patch that does apply must pass its dry run and change
    # nothing, because a check that only ever sees refusals passes just as well on a script that refuses everything.
    ('apply_patch refuses what it must and leaves the tree alone', bash(
        'bash -n tools/qa/apply_patch.sh\n'
        'if bash tools/qa/apply_patch.sh >/tmp/ap.usage 2>&1; then echo "apply_patch.sh accepted a run with no patch file"; exit 1; fi\n'
        'grep -q "usage:" /tmp/ap.usage || { echo "the no-argument run did not print its usage line"; cat /tmp/ap.usage; exit 1; }\n'
        'd=$(mktemp -d)\n'
        'f=$(mktemp -d)\n'
        'trap "rm -rf $d $f" EXIT\n'
        'mkdir -p $d/tools/qa\n'
        'cp tools/qa/apply_patch.sh $d/tools/qa/\n'
        'cd $d\n'
        'git init -q .\n'
        'git config user.email qa@example.invalid\n'
        'git config user.name qa\n'
        'printf "one\\n" > a.txt\n'
        'printf "GENERATED FILE - do not edit\\nbody\\n" > gen.txt\n'
        'git add -A\n'
        'git commit -qm base\n'
        'printf "%s\\n" "--- a/a.txt" "+++ b/a.txt" "@@ -1 +1 @@" "-one" "+two" > "$f/ok.patch"\n'
        'printf "%s\\n" "--- a/gen.txt" "+++ b/gen.txt" "@@ -1 +1 @@" "-body" "+other" > "$f/gen.patch"\n'
        'printf "%s\\n" "--- a/a.txt" "+++ b/a.txt" "@@ -1 +1 @@" "-three" "+four" > "$f/bad.patch"\n'
        'if bash tools/qa/apply_patch.sh "$f/gen.patch" >/tmp/ap.gen 2>&1; then echo "a patch touching a self-declared generated file was not refused"; exit 1; fi\n'
        'grep -q "declares itself generated" /tmp/ap.gen || { echo "the generated-file refusal did not name its reason"; cat /tmp/ap.gen; exit 1; }\n'
        'if bash tools/qa/apply_patch.sh --dry-run "$f/bad.patch" >/tmp/ap.bad 2>&1; then echo "a patch that does not apply passed its dry run"; exit 1; fi\n'
        'grep -q "dry-run FAILED" /tmp/ap.bad || { echo "the failed dry run did not say so"; cat /tmp/ap.bad; exit 1; }\n'
        'touch dirty.txt\n'
        'if bash tools/qa/apply_patch.sh "$f/ok.patch" >/tmp/ap.dirty 2>&1; then echo "a dirty tree was accepted"; exit 1; fi\n'
        'grep -q "dirty" /tmp/ap.dirty || { echo "the dirty-tree refusal did not name its reason"; cat /tmp/ap.dirty; exit 1; }\n'
        'rm -f dirty.txt\n'
        'bash tools/qa/apply_patch.sh --dry-run "$f/ok.patch" >/tmp/ap.ok 2>&1 || { echo "a patch that does apply failed its dry run"; cat /tmp/ap.ok; exit 1; }\n'
        'grep -q "dry-run OK" /tmp/ap.ok || { echo "the good dry run did not say OK"; cat /tmp/ap.ok; exit 1; }\n'
        '[ -z "$(git status --porcelain)" ] || { echo "the dry run changed the tree it was only asked to inspect"; git status --porcelain; exit 1; }\n'
        '[ "$(cat a.txt)" = "one" ] || { echo "the dry run wrote the patch to the tree"; exit 1; }'), {}),
    ('row helpers are defined where they are called', bash(
        'python3 tools/qa/helper_defs_check.py --self-test\n'
        'python3 tools/qa/helper_defs_check.py --scripts tools/qa '
        '--baseline tools/qa/helper_defs_baseline.txt'), {}),
    # THE BLINDNESS IN THE CHECK ABOVE IS THE POINT OF THIS ONE. helper_defs_check reads one script at a time, and on
    # 2026-12-14 that was exactly right and exactly useless: r07_rows.sh sourced lib/row_cells.inc.sh, the lib called
    # alive(), the driver defined nothing by that name, and the fault surfaced only inside a 20-minute device job as six
    # FAIL rows reading "app not running" over evidence of a live editor. This reads the driver's closure instead, and its
    # baseline is debt: the tree holds 585 accepted findings today, so what reds here is a NEW dependency going missing.
    # THE REDCHECK RAN ONLY INSIDE THE GATE'S gate-entry JOB, AND A SPLIT MOVED A ROW OUT FROM UNDER IT. e99e586d moved the R07 rows
    # to r07_rows.sh; closure_redcheck.sh kept grepping the monolith and printed "DRIFT: not in run_f01_f22.sh" for a row that was
    # alive, which redded run 49360027994's gate-entry job - the first place anything ran it. It needs no device (0.1s), so the
    # pre-push pass runs it too, and the next split that moves a row it mirrors reds before a push instead of inside a gate.
    ('closure redcheck', ['bash', 'tools/qa/closure_redcheck.sh'], {}),
    # THE REFRESH'S EXCUSE LIST IS READ AGAINST THE WORKFLOW THAT DOES THE COMPUTING, in both directions, so it cannot become a hand-list.
    ('aggregator-computed ids match the workflow', [PY, 'tools/qa/aggregator_check.py'], {}),
    ('aggregator-computed ids self-test', [PY, 'tools/qa/aggregator_check.py', '--self-test'], {}),
    # THE SABOTAGE WALK FOUND THIS TWICE IN ONE DAY AND PREPUSH CANNOT RUN THE WALK (about five minutes). The part of it that
    # caught both is a grep: a shell self-test with no sabotage switch. That half runs here in about a second.
    ('every shell self-test has a sabotage switch', [PY, 'tools/qa/mutation_harness.py', '--switches'], {}),
    ('lib edits state the entries they move self-test', [PY, 'tools/qa/lib_entries_check.py', '--self-test'], {}),
    # A GUARD NOBODY RUNS IS NOT A GUARD. arm_preamble_check.py shipped as a script that only a human ran, so nothing
    # could stop a push on it; it is here because host_all.py is what the push-triggered gate runs. Its five uncovered
    # cuts are recorded in tools/qa/arm_preamble_baseline.txt so it gates on a NEW one instead of reding on day one.
    ('arm preamble check', [PY, 'tools/qa/arm_preamble_check.py'], {}),
    ('arm preamble check self-test', [PY, 'tools/qa/arm_preamble_check.py', '--self-test'], {}),
    ('anr dismiss self-test', bash('bash tools/qa/anr_dismiss_selftest.sh'), {}),
    ('lib closure check', [PY, 'tools/qa/lib_closure_check.py', '--unresolved-ceiling', 'tools/qa/lib_closure_unresolved.txt'], {}),
    ('lib closure check self-test', [PY, 'tools/qa/lib_closure_check.py', '--self-test'], {}),
    # A WORKFLOW FILE THAT DOES NOT PARSE TAKES THE WHOLE RUN WITH IT, SILENTLY. On 2026-12-20 every run of
    # qa-control-builds.yml came back with zero jobs on four branches: one duplicated step at the end of `prepare` had
    # no run: and no uses:, which is invalid at the file level, and GitHub records that as a failed run with no jobs, no
    # log and no annotation. wf_lint reads the scripts a workflow names and cannot see this; this reads the file.
    ('every workflow step does something', [PY, 'tools/qa/workflow_step_lint.py'], {}),
    ('workflow step lint self-test', [PY, 'tools/qa/workflow_step_lint.py', '--self-test'], {}),
    # THE RUN-TIME HALF, AND IT NEEDS NO DEVICE. adb is stubbed on PATH, so the three cases that decided run 49340527279 -
    # helper missing, app dead, app alive - cost a second here instead of a twenty-minute emulator job, and the case that
    # reds is the one where a missing helper and a dead app write the same row.
    ('row guard self-test', ['bash', 'tools/qa/row_guard_selftest.sh'], {}),
    ('throttle burst line self-test', ['bash', 'tools/qa/throttle_burst_line_selftest.sh'], {}),
    # THE PUSH GATE'S CLASSIFIER, DRIVEN AGAINST FIXTURES. This registry is what the pre-push pass derives its subjects
    # from, so the classifier that decides whether a batch needs a build is measured by the pass that runs before that
    # build is asked for. A classifier stubbed to answer "not needed" to everything fails 10 of its 15 fixtures; one
    # that answers "needed" to everything fails 5. On 2026-12-27 the gate passed a tree that did not compile, and the
    # classifier is the part of that gate which can be wrong in the direction nobody notices.
    ('build gate classifier self-test', ['bash', 'tools/qa/build_gate.sh', '--self-test'], {}),
    ('release gate self-test', ['bash', 'tools/qa/release_gate.sh', '--self-test'], {}),
    ('release script self-test', ['bash', 'tools/qa/release.sh', '--self-test'], {}),
    # ACCEPT-ESC-TAP used to FAIL when its own tab-strip tap missed (run mf-cb6: 'tapped=no' beside a status
    # line the editor answered with). A tap that missed is NO-SIGNAL naming the tap; this holds the three cases.
    ('esctap verdict self-test', ['bash', 'tools/qa/esctap_verdict_selftest.sh'], {}),
    # ACCEPT-ROTATE-POPUP-RETRIGGER read +0 +0 in run 51932400213 with a file tail of "...=os.": the period of its "A."
    # trigger landed and the A did not, so the row judged a popup that never got a trigger typed at it. A trigger that
    # did not land is NO-SIGNAL naming the phase; this drives the four cases and the precedence between them.
    ('rt verdict self-test', ['bash', 'tools/qa/rt_verdict_selftest.sh'], {}),
    # Run fo-main's five tree-row FAILs read a screen the picker still held (grant refused): the tree rows must abstain
    # when the folder grant did not land, not judge rows ''. This drives the guard block in folder_open_rows.sh.
    ('folder grant guard self-test', ['bash', 'tools/qa/folder_grant_guard_selftest.sh'], {}),
    # THE RETRY THAT MADE A NO-SIGNAL ROW MEASURABLE HAS TO BE ABLE TO LIE. Run 49376692343's GAP-FS-READ was lost to a
    # swapped key ('sl' for 'ls'); one bounded retry, marked in the cell and counted in the summary, is the fix. This
    # fixture drives all four outcomes with vline stubbed, and a retry that quietly reads as a clean pass reds here.
    ('vline retry self-test', ['bash', 'tools/qa/vline_retry_selftest.sh'], {}),
    # THE GUARD THAT PASSED EXACTLY IN THE CASE IT WAS WRITTEN FOR. idle_wait reads an empty input line as idle, and the
    # toy prompt "keyport$ " strips to empty, so a dead pane passed it. shell_assert reads the terminal header and the
    # pane node, both from recordings in fixtures/shell_assert/, and the fixture goes red with the old behaviour restored.
    ('shell assert self-test', ['bash', 'tools/qa/shell_assert_selftest.sh'], {}),
    # THE MAP A ROW SENDS WITH IS NOT THE MAP IT ASSERTS WITH UNLESS SOMETHING CHECKS. A keymap row read `$K` without
    # declaring it anywhere and sent empty keycodes for every chord: the row's cells looked like measurements and the
    # device was never pressed. The fixture resolves the map, needs no device, and takes about a second, so it belongs
    # here rather than inside the row where only an emulator dispatch would run it.
    ('keymap keycode map self-test', ['bash', 'tools/qa/keymap_keycodes_selftest.sh'], {}),
    # NAMED CONDITIONS, SO A COMPLAINT CANNOT BE ABSORBED. A row that builds one verdict string, appends to it when
    # something is wrong and then tests the string for something else has an assertion that cannot fail - three times on
    # lsp_rename_cross_rows.sh, the last time producing a false PASS on its own CONTROL row. This fixture drives the helper
    # that replaces the shape, and it reds if the first false condition is not the one reported.
    ('named conditions report the first failure', ['bash', 'tools/qa/expect_selftest.sh'], {}),
    # THE TWIN OF THE CHECK ABOVE, AND IT WAS IN NO LIST EITHER. helper_defs_check catches a call with no definition
    # behind it; unassigned_reads_check catches a name that is read and nothing assigns, which is how caret_rows.sh sent
    # `input keycombination 113` for every Ctrl chord across three runs with no red anywhere in this suite. apply_patch.sh
    # runs it when someone lands a patch, which leaves a direct push, a rebase resolution or an edit to the baseline
    # reaching main with the check never having spoken - the same shape as the emitter check that existed and nothing
    # ran. Its self-test runs here too, so the 14 cases execute on every push instead of when someone remembers.
    ('names a script reads and nothing assigns', bash(
        'python3 tools/qa/unassigned_reads_check.py --self-test\n'
        'python3 tools/qa/unassigned_reads_check.py --scripts tools/qa '
        '--baseline tools/qa/unassigned_reads_baseline.txt'), {}),
    # THE TWO RECORDS OF ONE GAP. A script's `# no-signal allowed:` line is what the aggregate reads and what
    # control_assert reads in a leg; gate_entry.json's rows.no_signal_ids plus review_by is what a person reads.
    # Run 48718186345 red the gate on gap_rows.sh because the entry named GAP-FS-REVOKE and the script declared
    # nothing, and neither reader could see the other. Its self-test flips a date and an id and requires a red.
    ("an entry gap and its script's allowance agree", bash(
        'python3 tools/qa/allowance_entry_check.py --self-test\n'
        'python3 tools/qa/allowance_entry_check.py'), {}),
    # THE GATE ON THE TOOL THAT LANDS PATCHES. apply_patch.sh refused nothing on 800c8348 because nothing parsed
    # what it wrote, and the file it wrote did not import. Its self-test is that exact shape - an apostrophe inside
    # a single-quoted string - and the second line proves the whole tree parses, not only the last patch.
    ('a patch lands only what parses', bash(
        'python3 tools/qa/parse_written.py --self-test\n'
        'python3 tools/qa/parse_written.py $(git ls-files "tools/qa/*.py" "tools/qa/*.sh")'), {}),
    ('verdicts are not exit statuses', bash(
        'python3 tools/qa/verdict_arg_check.py --self-test\n'
        'python3 tools/qa/verdict_arg_check.py --scripts tools/qa'), {}),
    # THE CHECK EXISTED AND NOTHING RAN IT. emitter_args_check.py reads each script's own emitter definition and reports
    # every call site that passes fewer arguments than the emitter reads - the class that shipped R01-SAF-12MB-TEXT with a
    # blank cell in patch 20 and R01B-GOTO and R01B-SCROLL with blank cells in patch 25. It was written for exactly that
    # and was in no list, so neither red ever reached a gate. It runs here, and it reds until patch 23 clears the two
    # bracket_rows.sh sites: a known red the host table shows, not a silent one.
    ('emitter call sites pass the arguments their emitter reads', bash(
        'python3 tools/qa/emitter_args_check.py --self-test\n'
        'python3 tools/qa/emitter_args_check.py'), {}),
    # A SKIPPED CHECK IS INDISTINGUISHABLE FROM A PASSING ONE, AND UNTIL NOW THE POPULATION WAS A HAND-KEPT TABLE.
    # tools/qa/skippable_steps.md carried the rule and a count nothing read, so every step moved out of a job needed a
    # person to notice the table was wrong. This finds the population in the workflows and prints the number.
    # A SYMBOL DEFINED TWICE IS A SYMBOL SOMEBODY IS ABOUT TO FIX IN ONE PLACE. A row script that defines a function a
    # lib it sources also defines leaves the lib's body dead there, and a script that copies a lib function's body
    # without sourcing it has two copies that drift on the first fix. The baseline is the decision, one line per site
    # with its reason, and it may only shrink.
    ('a lib symbol is defined in one place', bash(
        'python3 tools/qa/lib_shadow_check.py --self-test\n'
        'python3 tools/qa/lib_shadow_check.py'), {}),
    # THE REASON IN THE FEATURE SLOT AND A FILENAME WHERE THE REASON BELONGS. The emitter takes (id, feature, status,
    # evidence); the arity check counts arguments and the flag check looks for a bare 0 or 1 in the feature slot, and
    # neither can see the two slots swap their jobs. This reads the slot the emitter itself prints in its Feature
    # column, and names the near shapes it cannot decide instead of staying silent about them.
    ('a reason in the feature slot and a filename in the evidence slot', bash(
        'python3 tools/qa/emitter_slot_shape_check.py --self-test\n'
        'python3 tools/qa/emitter_slot_shape_check.py'), {}),
    ('skippable steps are counted from the workflows', bash(
        'python3 tools/qa/skippable_steps_check.py --self-test\n'
        'python3 tools/qa/skippable_steps_check.py'), {}),
    ('row population matches what the script declares', bash(
        'python3 tools/qa/row_population_check.py --self-test\n'
        'python3 tools/qa/row_population_check.py --list'), {}),
    # ONE VERDICT PER ROW ID, WHICH POPULATION CANNOT ASK. Population compares id SETS, so a ledger that carries two
    # rows for one id with different verdicts has the same set as a ledger that carries one, and every reader keys by id
    # and takes one of them. The row job runs this on its own ledger; here it proves the check goes red on a
    # disagreement and stays green on a repeat that hides nothing.
    ('one verdict per row id in a ledger', bash(
        'python3 tools/qa/row_dup_check.py --self-test'), {}),
    ('no verdict runs a command substitution as a command', bash(
        'python3 tools/qa/verdict_expr_check.py --self-test\n'
        'python3 tools/qa/verdict_expr_check.py --scripts tools/qa'), {}),
    ('no-signal allowances are declared by id and in date', bash(
        'python3 tools/qa/allowance_check.py --self-test'), {}),
    # A NEEDLE THAT CANNOT MATCH HIDES A ROW FOREVER, AND SO DOES A ROW THAT NEVER GETS TO PASS. subfolder_restart_dirty.sh
    # asked the folder dump for 'sub/' for three days; the app renders a tree row as `text = row.name`, so the question
    # could never be answered yes and two rows behind it measured nothing while the row above read NO-SIGNAL. The needle
    # mode needs a run's own artifacts and cannot run here; --since reads the ledgers in the tree and does.
    ('every needle has a witness, and every row has passed since its own change', bash(
        'python3 tools/qa/needle_witness_check.py --self-test\n'
        'python3 tools/qa/needle_witness_check.py --since'), {}),
    # EVERY FIXTURE MUST BE LOOKING AT THE THING IT CLAIMS. The per-case rule proves a case can fail; this breaks the
    # helper the subject DECLARES in helper_targets.py and requires the subject to red. A subject that declares nothing
    # is a finding, and so is a declared target whose break leaves the subject green.
    # THE WALK IS SHARDED SO NO SUBJECT SITS NEAR THE WALL BY DESIGN. It cost 99s over 89 subjects, which is the whole
    # wall the pre-push pass runs in, so it could never be recorded there: the pass skipped the greens, started it with
    # whatever window was left, died inside it, and repeated. The subjects too slow for a slice are named, with their
    # measured costs and the walk those costs came from, in the harness's SLOW_SUBJECTS - that dict is the only place those
    # numbers live, so this comment cannot drift from them; they are walked as their own subject, which the pass declares
    # NOT MEASURED HERE and the gate's host job runs.
    # TWENTY-SIX SLICES, AND THE NUMBER IS A MEASUREMENT RATHER THAN A PREFERENCE. An eighth of the helper walk was 20
    # subjects and measured 176 seconds on 2026-12-26 - 13 of the 20 inside a 115-second call, the other 7 carried as debt -
    # because two subjects that had been cheap findings (a fixture with no declared target) became real walks the moment
    # their declarations landed. The rule is that a slice finishes inside the wall with room for the subject that ran before
    # it: 156 subjects over 26 slices is six each, about 53 seconds at the 8.8 s/subject that pass measured. A slice whose
    # summary cannot be reached is a slice that measures nothing, which is why the count is here with the numbers and not
    # in a comment somewhere else.
] + [
    ('every helper can be broken (shard %d of %d)' % (k + 1, HELPER_SHARDS), bash(
        'python3 tools/qa/mutation_harness.py --self-test\n'
        'python3 tools/qa/mutation_harness.py --helper --shard %d/%d' % (k, HELPER_SHARDS)), {})
    for k in range(HELPER_SHARDS)
] + [
    ('the slow helpers can be broken', bash(
        'python3 tools/qa/mutation_harness.py --helper --shard slow'), {}),
    # A READER THAT TAKES "THE FIRST" OF SOMETHING MUST REFUSE WHEN THERE IS MORE THAN ONE. gate_entry_check read a run
    # ledger with namelist()[0]; a qa-multi artifact holds ten, so it opened gap/results.md and judged gate_walk against
    # gap_rows' counts while every check stayed green. Narrow class only - a reader that chooses WHICH file to read - and
    # the baseline reds both ways.
    ('one candidate or a refusal', bash(
        'python3 tools/qa/first_of_many_check.py --self-test\n'
        'python3 tools/qa/first_of_many_check.py --scripts tools/qa'), {}),
    # A SELF-TEST THAT CANNOT FAIL IS A SIGNATURE ON WORK NOBODY DID. gate_entry_check.py printed "45 of 45 cases as
    # expected" over three lines that read WRONG and exited 0, and nothing ever asked it to fail. This flips one case in
    # every subject and requires a non-zero exit: 29 python modules with a self_test and 25 *_selftest.sh.
    # THE HARNESS MUST NOT LEAVE A MUTATED LIBRARY BEHIND WHEN IT IS KILLED. On 12 Dec the pre-push set was killed at 115
    # seconds, its children outlived it and kept walking, and for a couple of minutes lib/type_verified.inc.sh held `-ge`
    # where it should hold `-lt` while two other libraries were being rewritten. A human caught it by noticing one
    # unexpected modified file. The check kills the helper operator on the first observation of a dirty subject and
    # requires the tree byte-identical afterwards; it runs in a scratch worktree at HEAD, so it cannot race a reader.
    ('the harness restores on a kill', bash('bash tools/qa/kill_restore_selftest.sh'), {}),
    # EVERY LEG TAKES THE APK FROM ITS FIRST POSITIONAL, so a flag there is a path nobody validated: `leg.sh --selftest`
    # set APK to the string and ran the row, printing cells and saying nothing. One shared guard refuses a leading `-` in
    # the first AND second position, and this check holds every leg to it, so a new leg cannot be added without one.
    ('every leg that takes the apk refuses a flag there', bash(
        'python3 tools/qa/apk_guard_check.py --self-test\n'
        'python3 tools/qa/apk_guard_check.py'), {}),
    # EIGHT SLICES, BECAUSE ONE WAS 515 SECONDS. Measured on 2026-12-27: the whole case walk took 515s as a single
    # subject, on a shard whose floor is about 18 minutes - 8.6 minutes of one job spent inside one subject, which is the
    # largest remaining lever on the wall and the reason a red in it arrives late. The walk already takes --shard (the
    # prepush cuts it in four for the same reason), so this is a distribution and not a code change: eight slices of
    # about 21 subjects and 64 seconds each, spread across the four runners by the same label hash as every other
    # subject. The slices are named 'every self-test can fail (shard k of 8)' and prepush excludes the family by prefix.
] + [
    ('every self-test can fail (shard %d of %d)' % (k + 1, CASE_SHARDS), bash(
        'python3 tools/qa/mutation_harness.py --self-test\n'
        'python3 tools/qa/mutation_harness.py --shard %d/%d' % (k, CASE_SHARDS)), {})
    for k in range(CASE_SHARDS)
] + [
    # ONE crashed(), IN THE LIB. The gate members and the runner lost their copies in kp-170; forty-one other scripts
    # still carry one and are listed as debt. The check reds both ways, so the list can only shrink.
    # THE FRAMEWORK'S TIMEOUT LINE HAS TO NAME THE APP. anr_stallwatch.py has always attributed it; the monolith's
    # anr_fw_line did not, so ANR-INDUCE could PASS on another process's timeout with the app merely silent. Both readers
    # are now proved against the same pair of fixture lines, and this runs the shell half of that proof.
    ('the framework timeout line is attributed', bash('bash tools/qa/anr_fw_selftest.sh'), {}),
    ('one anr reader', bash(
        'python3 tools/qa/anr_reader_check.py --self-test\n'
        'python3 tools/qa/anr_reader_check.py --scripts tools/qa'), {}),
    ('every fresh() has one definition', bash(
        'python3 tools/qa/fresh_def_lint.py --self-test\n'
        'python3 tools/qa/fresh_def_lint.py'), {}),
    # THE THROTTLE ROW CANNOT ALWAYS MAKE ITS BURST. It needs two keystrokes inside cancelCompletionNs (70 ms) and an
    # adb input cannot promise that, so on 2026-12-28 it abstained with "the two characters arrived further apart than
    # the window" - a failure of the input, not a verdict. The answer is not a hook that widens the window until the row
    # goes green (a row that only passes under a widened window measures the hook, and nothing ships with it). The two
    # facts the row needs are asserted here, in the source that ships: the throttle branch hides with reason
    # require-throttle AND posts the deferred request, and the commit branch hides with reason commit. The device row
    # still owns the timing; this owns the shape.
    ('the throttle defers and the commit hides', bash(
        'python3 tools/qa/throttle_source_check.py --self-test\n'
        'python3 tools/qa/throttle_source_check.py'), {}),
    ('palette chords have a receiver', bash(
        'python3 tools/qa/palette_chord_check.py --self-test\n'
        'python3 tools/qa/palette_chord_check.py'), {}),
    # TWO CHECKERS THAT READ THE TREE AND ANSWER A QUESTION, AND THAT NOTHING RAN. They were two of the nine a reachability
    # census found reached by no root at all: wiring_tests.py asks whether every file a script sources exists, and
    # row_ids_dynamic.py asks whether a row id is a name or an English word in the id position. Neither needs a device, an
    # argument or a ledger, so a push-triggered host step is where they belong - and each is its own entry rather than one
    # joined body, so the runner's table names which one failed.
    ('every sourced file a script names exists', bash('python3 tools/qa/wiring_tests.py'), {}),
    ('a row id is a name, not an English word in the id position', bash('python3 tools/qa/row_ids_dynamic.py'), {}),
    # PTY_VLINE IS NOT IN THIS STEP ANY MORE. It sources pty_rows.sh for vline() with PTY_HELPERS_ONLY=1, but that
    # file requires a device at source time (lib/device_select.inc.sh), so on a device-free host the self-test abstains
    # rc=2 and prints SUBJECT-ABSTAINED: it can neither pass nor fail here, and its name in this list was a coverage
    # claim nobody measured. It belongs to the device-side set, and is not given a fixture to make it green - a fixture
    # invented for it would be measuring the fixture.
    #
    # AND THE STEP STOPS AT THE FIRST NON-ZERO, NAMING THE SCRIPT. The names used to be joined into one bash body, so
    # only the LAST one's exit status reached the step: a self-test that failed or abstained in the middle was a line
    # in the log and nothing else, and the step still read green over it. A step that cannot tell a pass from an
    # abstain is not a check.
    ('row self-tests that need no device', bash(
        'for t in %s; do\n'
        '  bash tools/qa/$t.sh || { rc=$?; echo "::error title=$t.sh exited $rc::this self-test returned $rc, and this step stops at the first one so an abstain cannot be swallowed into a passing step. rc=2 is an abstain (SUBJECT-ABSTAINED in its log); any other rc is a verdict about the thing it tests"; exit 1; }\n'
        'done' % ' '.join([
            'rt_mc_status_selftest', 'sel_band_selftest', 'r12_hover_selftest', 'ux2_exits_selftest',
            'gitwrap_perf_selftest', 'doc_rows_check_selftest', 'python_lsp_selftest', 'debug_row_selftest',
            'pty_texts_selftest',   # the dump reader reads content-desc, and the text-only read it replaced cannot
            'fresh_certified_selftest',   # the cold-start wait reads a dump it took, not whatever file is on disk
            'f13_grammar_selftest', 'ux2_menuscroll_selftest', 'bracket_selftest', 'f19_dumpfail_selftest',
            'env_precondition_selftest', 'gate_walk_selftest', 'menubar_seen_selftest',
            'qatouch_nocontrol_selftest', 'logcount_selftest', 'row_window_selftest', 'f06b_grid_why_selftest'])), {}),
    # THE WINDOW THE EMITTER CLOSES IS WHAT KEEPS AN EARLY ANR FROM FAILING EVERY LATER ROW (run 48225957126). Its
    # control is the pre-patch shape: with the close taken away the same two rows come out failed.
    ('sabotage reds the ledger window self-test', bash(
        'if SABOTAGE=1 bash tools/qa/row_window_selftest.sh >/tmp/row_window.sab.log 2>&1; then\n'
        '  cat /tmp/row_window.sab.log\n'
        '  echo "::error title=row_window_selftest: SABOTAGE=1 exited 0::a ledger whose window never closes must red this self-test"\n'
        '  exit 1\n'
        'fi'), {}),
    ('a forgotten mark is caught', bash('VIOLATION=1 bash tools/qa/logcount_selftest.sh'), {}),
    ('sabotage mode reds the logcount check', bash(
        'SABOTAGE=1 VIOLATION=1 bash tools/qa/logcount_selftest.sh && exit 9 || true'), {}),
    ('qatouch sabotage must go red', bash(
        't=qatouch_nocontrol_selftest\n'
        'if SABOTAGE=1 bash tools/qa/$t.sh >/tmp/$t.sab.log 2>&1; then\n'
        '  cat /tmp/$t.sab.log\n'
        '  echo "::error title=$t: SABOTAGE=1 exited 0::every predicate passing must red this self-test"\n'
        '  exit 1\n'
        'fi\n'
        'echo "$t sabotage: red as it must be - $(tail -1 /tmp/$t.sab.log)"'), {}),
    ('manual guard self-test', [PY, 'tools/qa/manual_guard.py', '--self-test'], {}),
    ('kotlin assert scanner self-test', [PY, 'tools/qa/r12_kotlin_assert_test.py'], {}),
    ('census evidence self-test', [PY, 'tools/qa/census_evidence_selftest.py'], {}),
    ('no row is held on a tree that carries it', [PY, 'tools/qa/ref_lint.py'], {'tree_ref': True}),
    ('ref lint self-test', [PY, 'tools/qa/ref_lint.py', '--self-test'], {}),
    # THE SUITE IS ITS OWN SUBJECT, BECAUSE THIS ONE WAS THE CHECK REPORTED TWICE. The subject above ran two lines: the
    # entry check's --self-test and the entry check itself. The second line is the same surface as 'entry check cached',
    # so a pass counting both counted one measurement as two. The check line goes with the duplicate; the 82-case suite
    # runs nowhere else in this pass, so it stays and is named for what it measures rather than for the claim it stood
    # beside.
    ('entry check self-test', [PY, 'tools/qa/gate_entry_check.py', '--self-test'], {}),
    ('the aggregate pins every job the gate runs', bash(
        'python3 tools/qa/aggregate_expected_check.py --self-test\n'
        'python3 tools/qa/aggregate_expected_check.py'), {}),
    ('a build run that is not this commit is refused', bash(
        'python3 tools/qa/build_guard.py --self-test'), {}),
    ('every script that starts the app suppresses the ANR dialog', bash(
        'python3 tools/qa/anr_setup_check.py --self-test\n'
        'python3 tools/qa/anr_setup_check.py'), {}),
    # THE KEY-WAIT SUBTRACTION IS A MEASUREMENT, SO IT IS TESTED LIKE ONE. Two instruments were wrong on real runs before this
    # one (frame statistics read across every pid; the duration of an adb call), and both were believed because nothing asked
    # the subtraction itself whether it could answer. These cases can fail: a line before the reference, another pid's line,
    # an action=1 line, a different key code, midnight, an unreadable reference and a missing log all have to read as they say.
    ('the app key wait is measured from the device clock and the app own line', bash(
        'python3 tools/qa/anr_keyline.py --self-test'), {}),
    # THE STALL TRIGGER IS A FILTER, SO IT IS TESTED IN BOTH DIRECTIONS. It must fire on this app's own stall at or over
    # the bar and stay quiet on another process's stall (the 48851744194 failure), under the bar, before the row's mark and
    # on the same stall twice. A trigger that cannot go quiet is as useless as one that cannot fire.
    ('the stall trigger fires on the app own report and on nothing else', bash(
        'python3 tools/qa/anr_stallwatch.py --self-test'), {}),
    # A WINDOW IS A CLAIM ABOUT WHICH MOMENT A NUMBER BELONGS TO. Run 48949309334 held the app for 3000ms, the app's own
    # log proved a 3035ms gap, and the cell printed 58 frames of pre-freeze jank as the hold's stall. This holds the
    # window arithmetic both ways: a stall outside the window is not counted, and a hold the log does not witness says so
    # instead of printing a smaller number as if it were the answer.
    ('the stall reading is restricted to the window the leg opened, and a hold the log does not witness is said', bash(
        'python3 tools/qa/anr_window.py --self-test'), {}),
    # A LEG THAT NEVER FIRED OWES ITS READER THE REASON, and the reason must be produced by the same value that decides
    # it. Run 48940896439's silence was read as "this app never stalls" while the out-of-reach leg had 240 frames in its
    # own window; this check holds the clause to its branch in both directions.
    ('an anr-stall leg that never fired names the precondition it missed', bash(
        'bash tools/qa/anr_stall_cell_selftest.sh'), {}),
    # A CLOCK A DURATION CAN BE TAKEN FROM. Run 48949307754 read a step at -553ms because ms() was the host's wall clock
    # and a step backwards turns an interval negative; this holds ms() to monotonic and to milliseconds.
    ('the cold-start clock is monotonic and in milliseconds', bash(
        'bash tools/qa/ready_clock_selftest.sh'), {}),
    # A BREAKDOWN THAT ONLY LOOKS DECOMPOSED IS THE CLASS THIS SUITE KEEPS REMOVING, so the cold-start split is checked
    # against the number printed beside it: a missing step, a step with no time, a total below the sum and a difference
    # one millisecond over the tolerance all have to read as they say, and the tolerance has to be in the clause.
    ('the cold start parts compose into the total printed beside them', bash(
        'python3 tools/qa/cold_start_split.py --self-test'), {}),
    # THE LEDGER BRANCH'S OWN README, CHECKED THE WAY A PUSH CAN STOP ON IT. --self-test proves the generator computes; it
    # does not prove the branch's README still says what the generator would write, which is the only thing a reader of
    # that branch depends on. --verify regenerates from the committed sample ledger and compares with the committed
    # expectation, so a change to the wording reds here on the push that makes it. Registered here rather than in
    # judging_baseline.txt because the baseline is debt with a reason, and this check can be made to judge today.
    ('the ledger branch README still says what the ledger generates', [
        PY, 'tools/qa/ledger_readme.py', '--verify', 'tools/qa/ledger_readme.sample.jsonl',
        '--out', 'tools/qa/ledger_readme.expected.md'], {}),
    # THE EXTRACTION GAP. On 2026-12-13 a caret extraction silently dropped a row and a key table and nothing noticed for
    # a night. Measured on 2026-12-23 with a three-case tree: a constant dropped with its read kept reds
    # unassigned_reads_check, but a guard dropped together with its call reds nothing on this tree - not that check, not
    # lib_closure (calls to definitions), not helper_defs (per script), not plain_copies (counts copies, never compares).
    # The arm manifest is the cover: every definition in the monolith gets a decision, and a `need` that is missing or
    # unreachable reds here.
    ('every arm manifest decides every definition in its monolith', ['python3', 'tools/qa/arm_manifest_check.py'], {}),
    # EXIT 2 HAS TWO STATES AND ONE CODE: a run that measured nothing, and a run that measured and cannot be judged. A
    # gap run with six PASS rows was reported as having measured nothing.
    ('exit tail sentence self-test', bash('EXIT_TAIL_SELFTEST=1 bash tools/qa/lib/exit_tail.inc.sh'), {}),
    # A DEVICE THAT DROPS BETWEEN TWO CALLS MAKES THE NEXT READ EMPTY, and a row that reads that as the product has
    # reported a failure about a screen it never saw.
    ('device guard self-test', bash('DEVICE_GUARD_SELFTEST=1 bash tools/qa/lib/device_guard.inc.sh'), {}),
    # SIX CHECKS THAT ONLY qa-gate.yml RAN. prepush and qa-host derive their whole subject set from this table, so a check
    # that is not here runs in one workflow and nowhere else - and source_path_check is the one whose failure every other
    # check passes: a source line that does not resolve dies on the device with 'No such file or directory' while the
    # patch reads clean.
    ('source paths resolve', [PY, 'tools/qa/source_path_check.py', '--scripts', 'tools/qa'], {}),
    ('a count names its subtree', [PY, 'tools/qa/pane_scope_check.py'], {}),
    ('a line count is not a node count', [PY, 'tools/qa/single_line_count_check.py'], {}),
    ('duplicate top-level declarations in one package', [PY, 'tools/qa/dup_toplevel_check.py'], {}),
    ('the matrix and the scripts agree', [PY, 'tools/qa/doc_rows_check.py', '--doc', 'tools/qa/QA_MATRIX.md', '--scripts',
                                         'tools/qa', '--direction', 'doc'], {}),
    # THE BASE IS NAMED HERE BECAUSE THIS TABLE IS ALSO PREPUSH'S SUBJECT LIST, and a lineage check without a base is a
    # check about nothing: it refuses cleanly when the ref is absent rather than passing.
    ('gate entries cite commits main holds', [PY, 'tools/qa/gate_entry_lineage_check.py', '--base', 'origin/main'], {}),
    ('f16 preview self-test', bash('bash tools/qa/f16_preview_rows.sh --self-test'), {}),
    ('frame diff self-test', bash('python3 tools/qa/frame_diff.py --self-test'), {}),
    # THE EVIDENCE ARM gap_rows.sh SOURCES, HELD IN THE TREE. A source line and a wrapper are not a fix unless the
    # arm fires: this asserts that a PNG cut off mid-write is a missing token, that a complete one is not, and that
    # gap_rows routes its cells through the arm at all. Redchecked both ways before it was added (arm removed ->
    # case 2 reds; wrapper stops consulting it -> case 3 reds).
    ('gap evidence arm self-test', bash('bash tools/qa/gap_evidence_selftest.sh'), {}),
    # A DANGLING GRAMMAR INCLUDE IS SKIPPED, NOT SUBSTITUTED, and that was settled by reading the pinned AAR's
    # source (the four file:line ranges are in the check's docstring and in THIRD_PARTY.md). What is left is drift: two
    # of the 48 unresolved pairs came in with the language work and nothing would have noticed a third. The baseline is
    # keyed on grammar plus target, never on a line, and it reds in both directions - a new dangling pair, and a
    # baseline pair that now resolves. Its population assertions (6907 entries, 275 external) are exact so a scan that
    # read nothing is a red rather than a pass.
    ('a new dangling grammar include reds', [PY, 'tools/qa/grammar_include_check.py'], {}),
    # AND THE THREE STATES THAT CHECK HAS TO TELL APART: clean, a new dangling pair, a stale baseline pair, a tree
    # that lost a grammar file, and a scan that read nothing. A check that cannot distinguish those is the family this
    # whole night was about.
    ('the dangling-include check tells its states apart', [PY, 'tools/qa/grammar_include_check.py', '--self-test'], {}),
    # THE COMPLETION KEYWORD TABLE AND THE EIGHT GRAMMARS IT CLAIMS TO COME FROM. The table is hand-built from the
    # TextMate grammars, so it drifts the moment a grammar moves - and drift here is silent, because a stale keyword
    # still looks like a keyword. This re-reads every grammar and files each word the table omits as noise,
    # not-a-keyword, decided-away or undecided, and an undecided word fails: "nobody decided" cannot hide in a report.
    # Registered here because a check that is not a subject in this table is a check nobody runs - that is what the
    # 2026-12-28 finding was, one layer up.
    ('the completion keyword table matches the grammars it cites', [PY, 'tools/qa/keyword_table_check.py'], {}),
    # THE POPUP PREDICATE, HELD ON THE WINDOW IT USED TO ACCEPT. A dot that publishes the snippet pack draws items=12
    # with h>0 and showing=true and jedi=0, and that window satisfied popup_items_probe until 2026-12-26, so two rows
    # judged a commit against a list of snippets. Case 1 is that window; cases 2-4 keep the predicate from passing by
    # refusing everything.
    ('popup items predicate self-test', bash('bash tools/qa/popup_items_selftest.sh'), {}),
    ('publish route reader self-test', bash('bash tools/qa/popup_publish_selftest.sh'), {}),
    # EVERY DECLARED ID GETS A ROW WHEN A SCRIPT STOPS. Four scripts wrote NO-SIGNAL rows for a hand-kept list of ids and
    # exited, so every id the list forgot never reached the ledger at all: run 51894428011 counted 82 of them, and
    # completion_ime_rows.sh's own list of eighteen was six short. The flush reads the declarations from the script with
    # the same reader row_population_check uses to call a row missing. This self-test is what makes that reader's answers
    # checked rather than trusted: it proves a written row is not written twice, that a run-time feature falls back to
    # the caller's sentence, and that a reader which cannot read the script says so instead of reporting an empty set.
    ('the stop-time flush writes every declared id', bash('bash tools/qa/unrun_rows_selftest.sh'), {}),
    # NO ROW STANDS ON BYTES THIS RUN NEVER WROTE, AND THE LEDGER IS WHERE THAT IS DECIDED. lib/row_evidence.inc.sh says
    # it and the shared writers apply it, but 54 of the 100 writers that append to results.md are local copies that never
    # call it. The sweep applies the rule once, to the ledger, at exit - so a row citing a name the run did not produce
    # stops being a verdict at the moment the run ends rather than when a reader notices months later. This self-test is
    # what keeps the sweep honest: a present file, an absent one, a source file, a device path, a row already saying
    # NO-SIGNAL, and a file written empty, with SABOTAGE=1 turning the sweep into the no-op it replaced.
    ('no row stands on bytes the run never wrote', bash('bash tools/qa/row_evidence_sweep_selftest.sh'), {}),
    # THE SWEEP ITSELF, NOT ONLY ITS SHELL SELF-TEST: the finding was that no push-triggered job named
    # row_evidence_sweep.py, so a push could not stop on it. Its --check mode needs a run's results.md and that run's
    # output directory, which a host does not have (it exits 2 in 2 ms with no results file), so what runs here is the
    # script's own self-test: the population it prints, and the local-writer number that has to move.
    ('row evidence sweep population', [PY, 'tools/qa/row_evidence_sweep.py', '--self-test'], {}),
    # A ROW WRITTEN AND EXITED 1 ON ONE LINE IS A STOP THE EXIT TAIL NEVER SEES, and on 2026-12-28 that stop was the
    # commonest thing in the suite: 79 scripts, the same line, adb install. The count is a check and not a note because
    # the number lived in a person's head and shrank from seven to seventy-nine without anyone being wrong on purpose.
    ('no row is written and exited 1 in one line', [PY, 'tools/qa/row_exit_check.py'], {}),
    ('row exit check self-test', [PY, 'tools/qa/row_exit_check.py', '--self-test'], {}),
    # THE STOP A LEG SAYS WHEN IT NEVER GOT ITS GRANT, driven on the host: the count is read off the ledger, a missing reason
    # is NOT-NAMED with the pass that lost it, and the code is 2. On 2026-12-28 that path wrote ten NO-SIGNAL rows and exited
    # 0, which is the one shape a caller cannot tell from a run that measured.
    ('a grant stop counts what it wrote and answers 2', bash('bash tools/qa/grant_stop_selftest.sh'), {}),
    ('sabotage reds the grant stop self-test', bash(
        'if SABOTAGE=1 bash tools/qa/grant_stop_selftest.sh >/tmp/grant_stop.sab.log 2>&1; then\n'
        '  cat /tmp/grant_stop.sab.log\n'
        '  echo "::error title=grant_stop_selftest: SABOTAGE=1 exited 0::a stop that answers 0 must red this self-test"\n'
        '  exit 1\n'
        'fi'), {}),
    # THE STOP ITSELF, ON A FAKE ADB. The device fact is a real one - a downgrade the device refused - and it cannot be
    # reproduced here; what this proves is what the stop writes, what it exits, whether adb's words survive into the cell,
    # and whether a two-word ADB still reaches the device.
    ('the install stop writes a precondition and exits 2', bash('bash tools/qa/install_stop_selftest.sh'), {}),
    # THE PICKER'S SCREEN IS THREE FACTS, AND ONE OF THEM COST TWENTY MINUTES OF DIAGNOSIS ON 2026-12-28: Android 11+
    # refuses Download as a tree and draws the refusal where the folder's contents would be, and a reader with one word for
    # "not there" sent its author looking for a folder the OS had refused to list. The three literal screens are the ones
    # that run drew, and SABOTAGE=1 makes every screen a listing, which is the shape this lib replaced.
    ('the picker screen is a refusal, a listing, or unreadable', bash('bash tools/qa/saf_picker_state_selftest.sh'), {}),
    ('sabotage reds the picker state self-test', bash(
        'if SABOTAGE=1 bash tools/qa/saf_picker_state_selftest.sh >/tmp/saf_picker_state.sab.log 2>&1; then\n'
        '  cat /tmp/saf_picker_state.sab.log\n'
        '  echo "::error title=saf_picker_state_selftest: SABOTAGE=1 exited 0::a refusal screen read as a listing must red this self-test"\n'
        '  exit 1\n'
        'fi'), {}),
    ('sabotage reds the install stop self-test', bash(
        'if SABOTAGE=1 bash tools/qa/install_stop_selftest.sh >/tmp/install_stop.sab.log 2>&1; then\n'
        '  cat /tmp/install_stop.sab.log\n'
        '  echo "::error title=install_stop_selftest: SABOTAGE=1 exited 0::the old FAIL-and-exit-1 stop must red this self-test"\n'
        '  exit 1\n'
        'fi'), {}),

    # THE EXIT CHAIN, AND THE THREE THINGS IT CAN DROP. Twenty-three scripts now run one handler at exit: the rows the
    # ledger is missing, the sweep over what those rows cite, and the emulator's own geometry back. The failure this
    # fixture is written against is a chain that drops a link on an error path - a flush that exits non-zero, a sweep
    # A ROW SCRIPT THAT CANNOT REACH A DEVICE MEASURES NOTHING. Registered as a gate while it is green, because a check
    # that passes and is not registered dies in its first week, and a check that passes and is registered stops the
    # regression. It reds on a row script with no adb and no helper that reaches one, and on a tree where it found no row
    # script at all - the zero from a failed read it caught in itself the first time it ran from the repo root.
    ('device reach', [PY, 'tools/qa/device_reach_check.py'], {}),
    ('device reach self-test', [PY, 'tools/qa/device_reach_check.py', '--self-test'], {}),
    # A LOGCAT READ THAT WRITES ITS OWN TAG SET CANNOT SEE A TAG IT DOES NOT NAME. lib/logcount.inc.sh:18 already names
    # KeyPort, KpPerf, KeyPortLsp and AndroidRuntime; seventeen reads write their own list instead, and a row asking for
    # KpPerf evidence reads a buffer that never carried it. Ratchet, because a read is not wrong - it is narrower than
    # the one source of truth. A script that reads the variable is green by construction, not by a list.
    ('logcat tags', [PY, 'tools/qa/logcat_tags_check.py', '--ratchet', 'tools/qa/logcat_tags_ceiling.txt'], {}),
    ('logcat tags self-test', [PY, 'tools/qa/logcat_tags_check.py', '--self-test'], {}),
    # L1'S CHROME FIGURE READ A FILE-TREE ROW. nb() matches text OR content-desc, so `nb L1$T 'fold.py'` returned the tree
    # row at y 439..470 rather than the tab strip, and chrome came out 77% for a layout whose editor spans y 84..630. The
    # strip is matched by its close button now, and an absent anchor abstains instead of reading as a chrome of zero.
    ('landscape tabstrip selftest', bash('bash tools/qa/landscape_tabstrip_selftest.sh'), {}),
    # A FUNCTION THAT DELEGATES TO ANOTHER AND CAN BE DELEGATED BACK TO, WITH NO BASE CASE. This is the shape that killed
    # the pairwise matrix job for six days: dump() called dump_to() when DUMP_SOURCE=file, dump_to() was `dump "$@" >
    # /dev/null`, and bash died of descriptor and stack exhaustion with exit 139 - no case, no verdict, four jobs at once.
    # THE KNOWN PAIR IS THE CONTROL AND IT IS IN THE POPULATION: lib/dump_source_selftest.sh plants the old shape on
    # purpose, so the check must find it, and a run that does not is a red rather than a quiet pass.
    # A ROW THAT READS THE SCREEN WITH NO GUARD JUDGES A SCREEN THAT IS NOT THERE. lib/dump.inc.sh:157 has dump_to():
    # it deletes the device file before the dump so a stale copy cannot survive, checks the exit code, checks the file
    # exists and is non-empty, checks freshness, and records the reason in DUMP_REASON. Thirty-eight sites under
    # tools/qa walk past it and call `adb shell uiautomator dump` themselves; a failed dump leaves the last good screen
    # on the device, so the row reports a verdict where it should abstain.
    # A RATCHET AT 38, NOT A CONVERSION: the existing sites are debt and converting them in one patch is the thing that
    # makes a patch unverifiable, so the number may only fall and the commit that converts a site lowers it. The
    # fixture that plants the unguarded shape on purpose is exempted by a rule with a reason, not by a lower number.
    ('a raw dump has no guard', [PY, 'tools/qa/raw_dump_check.py',
                                 '--ratchet', 'tools/qa/raw_dump_ceiling.txt'], {}),
    ('a raw dump has no guard self-test', [PY, 'tools/qa/raw_dump_check.py', '--self-test'], {}),
    ('mutual recursion', [PY, 'tools/qa/mutual_recursion_check.py'], {}),
    ('mutual recursion self-test', [PY, 'tools/qa/mutual_recursion_check.py', '--self-test'], {}),
    # that fails, a restore that fails - and the other failure is a cleanup trap a script sets later, which replaces
    # whatever handler was installed before it. Both are cases here, and the status case is there because a handler that
    # changed the script's exit status would turn a stop into a verdict.
    ('the exit chain runs flush, sweep and restore on every path', bash('bash tools/qa/exit_chain_selftest.sh'), {}),
    # AND THE SWITCH THAT PUTS THE FAULT BACK HAS TO RED IT, or the cases above are sentences about a chain nobody has
    # seen fail: SABOTAGE=1 joins the steps with && and the three "does not skip" cases must go red.
    # A PALETTE WITH NO ROWS IS NOT A FAILED ROUTE. Run 52011133547's two r11a palette rows wrote FAIL while the app's log
    # said `palette key ... mode=GIT rows=0`, so the palette had no row to open; the decision is now one function and this
    # drives its five states, including the rows=0 abstention and the SABOTAGE switch that turns it back into a verdict.
    ('a palette with no rows abstains instead of failing', bash('bash tools/qa/palette_rows_selftest.sh'), {}),
    ('the exit chain reds when its own switch is on',
        bash('if SABOTAGE=1 bash tools/qa/exit_chain_selftest.sh >/tmp/exit_chain.sab.log 2>&1; then\n'
             '  echo "::error title=exit_chain_selftest: SABOTAGE=1 exited 0::a chain that skips a step on a failed one must red this self-test"; exit 1\n'
             'fi'), {}),
    # THE ACCEPT ROWS' TRIGGER READER, AND THE PROOF THAT USED TO LIVE IN A COMMIT MESSAGE. trig() decides three rows'
    # preconditions (ACCEPT-ESC-FLIP, ACCEPT-TAB-FLIP, ACCEPT-POPUP-ITEMS-FLIP) from the one attribute that holds the
    # whole buffer, and it was anchored at the START of that attribute for months: the rows typed the trigger at EOF,
    # the reader asked for it at the beginning, and all three abstained on every run without anything going red. The
    # fixture lifts the function out of the row script - a copy of it here would stay green through a re-anchor - and
    # the switch below puts the prefix anchor back, so the cases are shown to tell the two readers apart.
    ('the accept rows ask whether the buffer ends with the trigger', bash('bash tools/qa/trig_reader_selftest.sh'), {}),
    ('the trigger reader reds when it is anchored at the start again',
        bash('if SABOTAGE=1 bash tools/qa/trig_reader_selftest.sh >/tmp/trig_reader.sab.log 2>&1; then\n'
             '  echo "::error title=trig_reader_selftest: SABOTAGE=1 exited 0::a reader anchored at the start of the attribute must red this self-test"; exit 1\n'
             'fi'), {}),
    # THE ORDER A NAME BECOMES AVAILABLE. bash -n checks syntax, not order: a call above the include that defines it parses
    # clean and fails at run time - or passes because an earlier row had already sourced the file. Ceiling 0 with a ratchet:
    # the tree it lands on is clean, so a rise is a regression and a fall needs the number lowered.
    ('source order', [PY, 'tools/qa/source_order_check.py', '--ratchet', 'tools/qa/source_order_ceiling.txt'], {}),
    ('source order self-test', [PY, 'tools/qa/source_order_check.py', '--self-test'], {}),
    # A TAP THAT LANDED IS NOT A SCREEN THAT CHANGED. tapt() returns 0 when the node was on screen and the press was sent;
    # on 2026-12-27 f16_preview_rows tapped a node that was there and the screen never moved (ed.xml and tree.xml, same md5
    # 25 s apart), and the row blamed the product. tapt_effect() measures the effect: dump, tap, dump, compare.
    ('tapt effect selftest', bash('bash tools/qa/tapt_effect_selftest.sh'), {}),
    # A TAP THAT LANDED IS NOT A SCREEN THAT CHANGED. tapt() returns 0 when the node was on screen; nothing looks at what
    # happened next. lib/screen.inc.sh's tapt_effect() does, and this counts the call sites that still do not - a ratchet,
    # because the check cannot tell a precondition tap from a tap that is the measurement.
    ('tapt effect', [PY, 'tools/qa/tapt_effect_check.py', '--ratchet', 'tools/qa/tapt_effect_ceiling.txt'], {}),
    ('tapt effect self-test', [PY, 'tools/qa/tapt_effect_check.py', '--self-test'], {}),
]


# THE CHILD THAT IS RUNNING, SO A KILL CAN REACH IT. A prepush pass that runs out of wall gets SIGTERM, and Python
# unwinds while the check it was waiting on keeps running: the sandbox then kills the whole tree with SIGKILL and no trap
# in the child runs. mutation_harness restores a mutation it applied on SIGTERM - so the child has to be told, not killed.
LIVE = {'proc': None, 'argv': None}


def terminate_live_child(grace=8.0):
    """Send SIGTERM to the check that is running and wait for it to put the tree back. True when something was told."""
    p = LIVE.get('proc')
    if p is None or p.poll() is not None:
        return False
    try:
        p.terminate()
    except OSError:
        return False
    try:
        p.wait(timeout=grace)
    except subprocess.TimeoutExpired:
        try:
            p.kill()
        except OSError:
            pass
        # AND THEN REAP IT. A killed child that is never waited for stays a zombie until this process exits, and a zombie
        # answers os.kill(pid, 0) - which is how a dead pass came to look like a live one in .git/prepush.lock. The lock
        # now reads the process state as well, and this stops the zombie existing at all.
        try:
            p.wait(timeout=5)
        except subprocess.TimeoutExpired:
            pass
    LIVE['proc'] = None
    return True


def subject_path(argv):
    """The file a check runs, when it runs one; None when its subject is a command line rather than a file.

    A registry entry is either `[python, some/file.py, ...]`, `[bash, some/file.sh]`, or an inline `bash -c '...'`. Only
    the first two name a file that has to be in the tree, and only those can be absent.
    """
    if not argv:
        return None
    head = os.path.basename(argv[0])
    if argv[0] == PY or head.startswith('python'):
        if len(argv) > 1 and argv[1].endswith(('.py', '.sh')):
            return argv[1]
        return None
    if head in ('bash', 'sh'):
        if len(argv) > 2 and argv[1] == '-c':
            return None
        return argv[1] if len(argv) > 1 else None
    return argv[0] if head.endswith(('.py', '.sh')) else None


def run_checks(checks, stream=True):
    """Run every check, whatever the ones before it did. Returns (rows, failed)."""
    rows = []
    for label, argv, opts in checks:
        # A SUBJECT THAT IS NOT IN THE TREE IS NOT A CHECK THAT FAILED, AND UNTIL THIS EXISTED THE SUITE COULD NOT TELL.
        # tools/qa/host_all.py named tools/qa/gate_coverage_check.py for two days and that file has never been in main's
        # history; the run reported `command not found`, which is a non-zero exit, which is a red - so a missing file read
        # as a failing check and nobody went looking for the file. Same shape as the nine gap rows, the palette regex and
        # the census: a count that describes something other than what exists. The row is its own verdict, rc is None so
        # no exit status can be printed for it, and the run still fails, because a check nobody can run is not a pass.
        subject = subject_path(argv)
        if subject and not os.path.exists(subject):
            if stream:
                print('\n===== %s' % label, flush=True)
                print('  MISSING  %s  (no such file: %s)' % (label, subject), flush=True)
            rows.append((label, False, None, 'MISSING: no such file %s' % subject, False))
            continue
        env = dict(os.environ)
        if opts.get('tree_ref') and not env.get('TREE_REF'):
            try:
                env['TREE_REF'] = subprocess.run(['git', 'rev-parse', '--abbrev-ref', 'HEAD'],
                                                 capture_output=True, text=True).stdout.strip() or 'main'
            except OSError:
                env['TREE_REF'] = 'main'
        if stream:
            # FLUSHED, BECAUSE THE RUN PAGE IS THE ONLY PLACE A READER CAN SEE THIS WHILE IT RUNS. Twenty-two minutes of
            # silence and a hung subject look identical from outside, and the host checks are the longest run on the
            # tree: a header that sits in a buffer until the step ends is a header that says nothing about where the
            # run is. The prepush prints one line per subject for the same reason.
            print('\n===== %s' % label, flush=True)
            t0 = time.monotonic()
        # POPEN RATHER THAN run(), so the child is reachable by the kill path above: run() gives the caller no handle
        # while it is blocked, which is exactly when the wall arrives.
        p = subprocess.Popen(argv, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        LIVE['proc'], LIVE['argv'] = p, argv
        try:
            so, se = p.communicate()
        finally:
            LIVE['proc'] = None
        out = (so or '') + (se or '')
        if stream and out:
            print(out.rstrip())
        ok = (p.returncode != 0) if opts.get('expect_fail') else (p.returncode == 0)
        # A SUBJECT WHOSE EVIDENCE CAN ONLY EXIST ELSEWHERE IS SKIPPED, NOT RED. 'entry check cached' needs a cache built
        # from the network, and the build of the cache tool on a developer's machine cannot fetch: that used to be a red
        # every local prepush after an entry change, which teaches everyone to ignore the subject and is how a real red
        # in it gets missed. skip_rc names the one exit code that means "this subject measured nothing here"; the row is
        # recorded as SKIPPED with the child's own sentence, and it is not counted as a problem.
        skip_rc = opts.get('skip_rc')
        skipped = skip_rc is not None and p.returncode == skip_rc
        if skipped:
            ok = True
        rows.append((label, ok, p.returncode, out, skipped))
        if stream:
            print('  %s  %s  (%.1fs)' % ('SKIPPED' if skipped else ('PASS' if ok else 'FAIL'), label,
                                         time.monotonic() - t0), flush=True)
    return rows, sum(1 for r in rows if not r[1])


def self_test():
    """A failing check must not stop the ones behind it, and the run must still fail."""
    marker = os.path.join(os.environ.get('TMPDIR', '/tmp'), 'host_all_selftest_marker')
    if os.path.exists(marker):
        os.remove(marker)
    checks = [
        ('first passes', [PY, '-c', 'print("first ok")'], {}),
        ('second fails', [PY, '-c', 'import sys; print("second red"); sys.exit(3)'], {}),
        ('third still runs', [PY, '-c', 'open(%r, "w").write("ran"); print("third ok")' % marker], {}),
        ('a sabotage check that must red', [PY, '-c', 'import sys; sys.exit(1)'], {'expect_fail': True}),
        ('a sabotage check that wrongly stays green', [PY, '-c', 'print("green")'], {'expect_fail': True}),
        # A SKIP IS NOT A PASS AND NOT A FAILURE. The row records which one it was, and the run's failure count does not
        # include it - the difference between "this measured nothing here" and "this measured a red".
        ('a subject whose evidence is elsewhere', [PY, '-c', 'import sys; print("SKIPPED-LOCAL: no network"); sys.exit(4)'],
         {'skip_rc': 4}),
        ('a subject that exits the skip code for another reason', [PY, '-c', 'import sys; sys.exit(4)'], {}),
    ]
    rows, failed = run_checks(checks, stream=False)
    cases = []
    skip_row = [r for r in rows if r[0] == 'a subject whose evidence is elsewhere'][0]
    red_row = [r for r in rows if r[0] == 'a subject that exits the skip code for another reason'][0]
    cases.append((skip_row[4] and skip_row[1] and not red_row[1] and not red_row[4],
                  'a skip_rc exit is recorded as SKIPPED and is not a failure; the same code without skip_rc is'))
    cases.append((rows[2][1] and os.path.exists(marker),
                  'a check after a failing one still ran (its marker file exists)'))
    cases.append((not rows[1][1], 'the failing check is recorded as failed'))
    cases.append((failed == 3, 'the run fails: one real failure, one sabotage that stayed green, and the skip code '
                                'exiting on a subject that did not declare it'))
    cases.append((rows[3][1], 'a sabotage check that exits non-zero counts as passing'))
    cases.append(([r[0] for r in rows] == [c[0] for c in checks], 'the table names every check, in order'))
    # THE SHARDING IS PROVEN, NOT ASSUMED. A sharding that runs all but a few of the registry's subjects reads exactly like a green one, and
    # the seventeen it skipped are the ones nobody looks for again. These cases assert the property the runners depend
    # on, and the third one is the sabotage: a registry with a duplicate label must be refused rather than counted twice.
    ok4, why4 = verify_shards(CHECKS, 4)
    cases.append((ok4, 'four shards cover the registry exactly once (%s)' % why4))
    ok1, _ = verify_shards(CHECKS, 1)
    cases.append((ok1, 'one shard is the whole registry'))
    dup = CHECKS + [CHECKS[0]]
    okdup, whyd = verify_shards(dup, 2)
    cases.append((not okdup, 'a duplicated subject is refused (%s)' % whyd))
    small = [c for c in CHECKS if c[0] != CHECKS[3][0]]
    # THE FIXTURE HAS TO HAVE REMOVED SOMETHING. verify_shards(small, 3) is satisfied by a registry of one as easily as
    # by a registry of all-but-one, so the filter could be inverted and the case below still passed - it was asserting a
    # fixture it built rather than the result. The size is asserted first, so the filter has to do its job.
    cases.append((len(small) == len(CHECKS) - 1,
                  'the smaller registry drops exactly one subject (%d of %d)' % (len(small), len(CHECKS))))
    oks, whys = verify_shards(small, 3)
    cases.append((oks, 'a shard of a smaller registry still covers all of it (%s)' % whys))
    # THE VERDICT IS COUNTED AFTER EVERY CASE IS APPENDED. This loop used to run BEFORE the shard section appended its
    # five cases, so none of them was ever counted: they were built, appended, and then only included in the printed
    # total as passes. A case appended after the count is not a case, and the harness named two of them as flips that
    # changed nothing before this line existed - the duplicate-refusal sabotage among them, which is the one that
    # proves a sharding that counts a subject twice is refused.
    # THE MISSING VERDICT, PROVEN WITH A SUBJECT THAT IS NOT THERE. The case below is the defect that started this: a
    # registry entry naming a file no commit ever added, reported as a red instead of as an absence.
    miss = [
        ('a subject that is not in the tree', [PY, 'tools/qa/this_file_was_never_in_the_tree.py'], {}),
        ('the check after a missing one still runs', [PY, '-c', 'print("ran")'], {}),
        ('a subject that is in the tree is not called missing', [PY, 'tools/qa/host_all.py', '--list'], {}),
    ]
    mrows, mfailed = run_checks(miss, stream=False)
    cases.append((mrows[0][2] is None and not mrows[0][1] and 'MISSING' in mrows[0][3],
                  'a subject that is not in the tree is MISSING, with no exit status and no false red'))
    cases.append((mrows[1][1], 'the check after a missing one still runs'))
    cases.append((mrows[2][1], 'a subject that is in the tree is not called missing'))
    cases.append((mfailed == 1, 'a missing subject fails the run (%d failed)' % mfailed))
    cases.append((subject_path([PY, 'tools/qa/host_all.py']) == 'tools/qa/host_all.py'
                  and subject_path(bash('echo hi')) is None,
                  'the subject reader names a file for a file check and nothing for an inline command'))

    bad = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    print('host_all self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def shard_of(checks, i, n):
    """The i-th of n shards, 1-based: a subject's shard is md5(its label) mod n.

    BY LABEL AND NOT BY POSITION, and the numbers are why. Position is the obvious rule and it clusters: the eight
    mutation-harness shards sit next to each other in the registry and are the heaviest subjects in it, so on the
    per-subject durations this tree has measured, four positional shards came out x2.38 apart with the slowest at 38% of
    the total. Hashing the label spreads them: four shards, x1.79 apart, slowest at 33%. A hash of the LABEL is also
    stable as the registry grows - a subject added anywhere does not move the others between shards - which a positional
    rule cannot promise and a hand-kept list never delivers.
    """
    if not 1 <= i <= n:
        raise SystemExit('--shard %d/%d: the shard number is 1..%d' % (i, n, n))
    return [c for c in checks if _bucket(c[0], n) == i - 1]


def _bucket(label, n):
    """A stable bucket for a label. md5 and not hash(): Python salts hash() per process, so the shards would disagree
    between the runner that runs one and the job that verifies the partition."""
    return int(hashlib.md5(label.encode('utf-8')).hexdigest(), 16) % n


def verify_shards(checks, n):
    """(ok, sentence) for a claim that n shards cover the registry exactly once.

    THE FAILURE THIS EXISTS FOR: a sharding that runs 240 of 247 subjects reads exactly like a green one, and the seven
    it skipped are the ones nobody sees again. So the partition is proven before any runner uses it - every subject in
    exactly one shard, and the union equal to the registry.
    """
    seen = {}
    for i in range(1, n + 1):
        for label, _argv, _opts in shard_of(checks, i, n):
            seen.setdefault(label, []).append(i)
    twice = sorted(l for l, v in seen.items() if len(v) > 1)
    missing = sorted(set(c[0] for c in checks) - set(seen))
    if twice or missing:
        return False, ('%d shard(s): %d duplicate subject(s)%s, %d not in any shard%s'
                       % (n, len(twice), (': ' + ', '.join(twice[:5])) if twice else '',
                          len(missing), (': ' + ', '.join(missing[:5])) if missing else ''))
    sizes = [len(shard_of(checks, i, n)) for i in range(1, n + 1)]
    return True, ('%d shard(s) cover all %d subject(s) exactly once; sizes %s'
                  % (n, len(checks), ', '.join(str(x) for x in sizes)))


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--verify-shards' in argv:
        n = int(argv[argv.index('--verify-shards') + 1])
        ok, sentence = verify_shards(CHECKS, n)
        print(('shards OK: ' if ok else 'SHARDS BROKEN: ') + sentence)
        return 0 if ok else 1
    if '--list' in argv:
        for label, _argv, _opts in CHECKS:
            print(label)
        return 0
    checks = CHECKS
    if '--shard' in argv:
        i, n = argv[argv.index('--shard') + 1].split('/')
        checks = shard_of(CHECKS, int(i), int(n))
        print('shard %s/%s: %d of %d subject(s) run here' % (i, n, len(checks), len(CHECKS)), flush=True)
    if '--only' in argv:
        want = argv[argv.index('--only') + 1]
        checks = [c for c in CHECKS if c[0] == want]
        if not checks:
            print('no check named %r' % want, file=sys.stderr)
            return 2
    rows, failed = run_checks(checks)
    nskip = sum(1 for r in rows if len(r) > 4 and r[4])
    nmissing = sum(1 for r in rows if r[2] is None)
    print('\n===== host checks: %d ran, %d passed, %d failed, %d skipped locally'
          % (len(rows), len(rows) - failed - nskip, failed, nskip))
    if nmissing:
        print('  %d subject(s) are named by this registry and are not in the tree' % nmissing)
    for label, ok, rc, _out, *rest in rows:
        skipped = bool(rest and rest[0])
        # A MISSING SUBJECT HAS NO EXIT STATUS. Printing "(exit None)" or formatting an int from it is how this row would
        # become a traceback that says less than the fact it stands for.
        state = 'MISSING' if rc is None else ('SKIPPED' if skipped else ('PASS' if ok else 'FAIL'))
        print('  %s  %s%s' % (state, label, ' (exit %d)' % rc if state == 'FAIL' else ''))
        # A FAILED SUBJECT IS ANNOTATED BY THE THING THAT DECIDED IT. On 2026-12-23 a run page showed three error
        # annotations - two budget ratchets and the step's own exit code - while the one real failure was a plain FAIL
        # row in the log and nothing on the page. Anyone reading the run summary rather than the log saw a run with two
        # findings when it had three. A subject reds on its own exit status, so that status is what has to speak here;
        # the row stays exactly as it was for every reader and every parser that counts rows.
        if state == 'FAIL':
            print('::error title=host check failed::%s (exit %d)' % (label, rc))
        elif state == 'MISSING':
            print('::error title=host check missing::%s is named by the registry and is not in the tree' % label)
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
