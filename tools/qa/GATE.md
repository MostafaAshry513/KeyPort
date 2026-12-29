# KeyPort gate definition (draft for docs/, from Mostafa's 2026-12-04 instruction)

A build is not ready to hand over until all four parts pass on the SAME APK.

## 1. Every feature has rows
A feature is not done until rows exist for it. A row asserts one behaviour from a signal the build actually
produces (the saved file, the accessibility tree, the shell, or the app's own log) and fails loudly: no row may
pass by reading the same value before and after the change it is meant to separate. A MANUAL row is never a PASS.

## 2. Every new feature is tested together with all the others
Each feature's rows run alone AND on a build that carries every earlier feature. A new feature triggers a full
regression of all prior rows on the same build: the gate is the whole set, never a subset chosen for convenience.
A regression row that goes red blocks the feature that caused it, even when the feature's own rows are green.

## 3. The manual-style walk, with frames
Before hand-off, `tools/qa/gate_walk.sh <apk> <outdir>` walks the app the way Mostafa does and captures a frame per
step: fresh install, first launch, Welcome, tabs (new, close, close the last one), opening a file and saving it,
split, settings, theme, fast fling, terminal with the keyboard shown and hidden, find and clipboard bars, Arabic.
Every step writes a row; a step whose frame is missing is a FAIL. The MANUAL rows are his eye on the frames.

## 4. The gap rows
`tools/qa/gap_rows.sh` holds the behaviours he found wrong on his own device (2026-12-04): a new untitled tab after
closing Welcome, a settings page that is not full screen, a theme that reaches the editor only, a fast fling that
rebounds, an extra newline in the terminal when the keyboard shows or hides, and a split that leaves empty panes on a
non-text tab. Each row states the desired behaviour, so a red row is the reproduction of his report.

## 5. Why the census constructs the real Activity
Run 47712793650 (955834a48) compiled for debug and release and still could not launch: a performance-instrumentation
commit (8a3f971, GIT-WRAP-PERF) added `private val perfLog = (applicationInfo.flags and FLAG_DEBUGGABLE) != 0` to
MainActivity, a property initializer that reads a context member before attachBaseContext has given the Activity a
base. Kotlin compiled it, and the tests that do not construct MainActivity were untouched. Five that do construct it
went red with "this.mBase is null" and the build was correctly refused. A gate that only counts rows, or only
compiles, or only runs tests that never instantiate the Activity, cannot see this class of defect; that is the
argument for the census and for at least one row per screen that builds the real Activity.

## 6. A row that asserts on saved bytes proves the write first
A row that reads back bytes the app is supposed to have written must first require evidence that the app wrote them:
a typed marker present in those bytes, or a value the app renders into a view that only the write can produce (the
status line, below), and it reports NO-SIGNAL, never PASS, when the evidence is absent. Without that, the row
cannot tell "wrote the wrong bytes" from "wrote nothing", because a save that arms the conflict guard
(MainActivity.write:4576 for the local path, MainActivity.save:4535 and :4540 for the remote one) returns before it
touches the file and leaves the fixture exactly in the state the row expects: the F19-WIN1252 row
(F19-WIN1252) reads the fixture's own `e9` and calls it a correct save, and the three remote-CRLF diagnostic variants
(F12-REMOTE-END, F12-REMOTE-TYPE, F12-REMOTE-CRLF) assert the fixture's own `line1`. Two rows already do it, and they are the pattern to copy rather than an
ideal to aim at: F07-SFTP-SAVE requires the typed `zz` in the server file, and R09-REPLACE requires `HOLA` in the file
on disk after APPLY. A row that asserts a file did NOT change (F06-FOCUS) cannot fail on a build that does nothing;
it carries a NO-CONTROL marker rather than a rewrite, because that assertion is the point of the row.

A Toast is not a proof. It is not in the accessibility tree, so a dump cannot see it, and a check that greps the dump
for a toast's text passes on every build whether the toast appeared or not. Two rows were built that way tonight: F19-*'s
pair counted `Line endings: CRLF` after tapping Change-line-ending, and the charset row looked for `as UTF-8`. Both read
zero on a build where the command had run, which sent the F19-* pair to NO-SIGNAL on every leg of every run for a night,
and would have made the charset row pass on the build the fix replaced. What can be seen is the status line: it carries
the charset and the line ending (`StatusLine.compact` through `EncodingTools.label`) and the dumps show it flipping
`UTF-8  LF` to `UTF-8  CRLF` on the tap. So the second option above is a value the app renders into a view, never a
toast, and a toast is a message to a person, not evidence for a script - and neither is the absence of one, since a
row asserting that no toast appeared is making a claim about something the dump never contained, in both directions.

A rule kept in one script's comment does not travel. `tools/qa/r12_rows.sh` has said since run 47227562493 that
a system Toast is its own window and does not appear in the uiautomator dump - in that run the rename and the upload both
happened and both toasts read empty - and that script proves its two saves with the tab's dirty dot instead, labelling
its toast reads "evidence only" and keeping them out of every pass criterion. The F19-* pair was written afterwards,
against a toast. The knowledge existed, with the reason and the run that taught it, and it reached one script's reader.
That is why this rule is here rather than in a comment: a grep for a toast string is not a toast proof, and the
difference is a call site.

## 7. A number in a comment states how it is reproduced
A comment may state a number only if it also states how that number is reproduced, because a number without its
method is not wrong, it is undefined, and an undefined number invites the next reader to re-derive it: `app/src/test`
measured three ways on this tree gives 88 line-anchored top-level class declarations, 121 declarations (118 distinct
names), and 76 top-level classes holding a `@Test`. That is why the census no longer stores a count:
run's own artifact, which prints `Population: N classes reported`, and names the reference run, rather than against
a grep of the tree. A tree-derived count may be kept as a tripwire - if the run reports 76 or more classes the
constant is stale and the run says so - but never as the gate's population. The figures above are one scanner's: a
narrower one (class/object, modifiers and annotations on the same line) gives 86 line-anchored declarations, 99 at
any indentation, 98 distinct names and the same 76 with a `@Test`. Two scanners, two answers, which is the point -
the constant is compared against the run, and these numbers are only here to show why it has to be.

## 8. A claim about what the code does names the places that could do it
Before asserting that something is or is not done, name every place that could do it and say which ones were
checked, because tonight's dead claims all died the same way: a behaviour decided in more than one place, reported
from one of them. The remote open path looks like it never sets an encoding (MainActivity.kt:3128 builds the Doc with
`remote` and `remoteMtime` only) and it does set one two calls away, in `LargeOpen.apply` (LargeOpen.kt:37-38,
`doc.enc = pr.enc`, where `pr.enc` is `EncodingTools.decode`'s own reading of the bytes). The gap was in restore,
not in open: the hot-exit rebuild set `enc` to UTF-8 from the stored line ending alone, and `Persist.Meta` carried
`diskMtime`, `remoteMtime` and `remote` but no charset, so a cp1252 file on the server came back as UTF-8 and saved
with a plain "Uploaded". a1aca7c closed it for the remote branch (MainActivity.kt:4642 now calls
`HotStore.restoredEncoding`, and `Persist.Meta` at Persist.kt:25 carries the charset) and left the sibling at
MainActivity.kt:4654 still building `EncodingInfo("UTF-8", ...)` by hand, which is the same sentence one branch
lower - the rule is not satisfied by fixing the site you found. A row's precondition is the same discipline in the
harness: it exists because a row must prove it reached its subject before it judges it.

The same rule applies to what is on the remote rather than in the tree: a claim about a branch or a commit comes from
`git fetch`, a clone or the API, never from a rendered page. A cached page render answered `commits/main` with a sha
main had already moved past, three times in a row, and agreed with itself every time; `git fetch` had the real one.
A tool that repeats the same stale answer is not corroboration - it is the same read twice.

## 9. A number a reader cannot reach after the run is not evidence
A gate that prints its population has done half the job. The census step's stdout is redirected into
`$GITHUB_STEP_SUMMARY`, so "Population: N classes reported, M expected" exists on the run page and nowhere a script or an
artifact can reach it: the log archive of run 47715354826 holds a green census step with no population line in it at all,
and the verdict rested on the artifact plus an exit code that does not say what it counted. So the census writes
`CENSUS.txt` into `app/build/test-results/testDebugUnitTest/` on **every** exit path, red ones included, and
`unit-test-reports` uploads it next to the XMLs: the number and its expected value sit beside the results they judge.
`tools/qa/census_evidence_selftest.py` is the row for it - green writes `verdict=ok` with 75/443, one class missing
writes `verdict=incomplete` with 74, and a census with its `record()` calls stripped writes no file at all, which is the
control that stops the row passing on any census whatsoever. The file is a statement by the gate, never something read
back to decide anything.

An artifact's name is not evidence of its contents either. A file uploaded as `unit-test-reports` is whatever the path
glob matched, and an artifact listing orders by upload time, which can put two artifacts in the opposite order to their
meaning. Read the job log that produced the artifact and open the artifact, before citing either. The python-lsp control
on run 47714243938 is the worked case: `control-python_lsp_rows.sh-0` (id 16015121993) says `Mutation applied: none` and
holds the all-pass results, while `...-1` (id 16014623889) holds the mutated run - the indices are the reverse of the
meaning, and the ids are the reverse of the indices. A verdict read by name alone would have concluded that the mutation
reddened nothing. What settles it is the artifact's own `results.md` and the job that uploaded it, not the name.

A filter that skips silently is another way for a row to stop existing. `tools/qa/control_matrix.py` skips
every matrix entry whose `ref` names another tree and prints one line, so a row held on a branch that has landed runs
nowhere and fails nothing: in the output it is indistinguishable from a row that was never written. `tools/qa/ref_lint.py`
refuses that and counts the holds it allows.

A leg that says "green" has not said how much of itself it measured. Run 47722575092's plain leg passed one direction,
hit its NO-SIGNAL precondition on the other, and came back green: the gate's floor was "no FAIL and at least one PASS",
so a leg whose expectation was both directions went green on one. The expectation now carries the count it requires -
`green:2` for a pair where both directions must pass, `red:1` for a mutation leg that must red one row and leave the
other passing - and the zero-PASS case is that count read at 0 rather than a string of its own. A count the gate asserts
is the difference between a green that means "both" and a green that means "something".

A red leg may not carry a NO-SIGNAL row. A row that reports NO-SIGNAL measured nothing, and the mutation leg exists
to prove the mutation reached the row: a row that never ran cannot be part of that proof, however many other rows went
red. The assertion counts NO-SIGNAL rows and refuses the leg with the count in the sentence, so the hole is named rather
than absorbed into a PASS count that still adds up. On a green leg the required PASS count already catches the same
shape - one PASS and one NO-SIGNAL is a leg that measured half of itself - which is why the refusal is specific to red.

The column is no longer optional. `tools/qa/control_matrix.py` holds the matrix and refuses an entry that states no
number, a count below 1, and a mutation leg that states a green expectation - each refused by name, in a sentence that
says which of the three it is. All three were live on main at 1ce47ebc: a mutation leg with no number failed as "1
row(s) failed on a build that was expected to pass them" rather than asserting that it had reddened the row it was
built to red, and a green leg on a script with eight rows could come back green on one of them.

The column can also name rows, and that is the form to use when a leg's claim is about particular rows rather than a
number: <!-- qa-quote: an example verdict string, ids as they appear in results.md -->`rows:R03-TABRENAME=PASS,R03-DELOPEN-SAY=MANUAL`<!-- /qa-quote -->. It carries two rules a count cannot. A named row that never
appears in results.md is a defect, so a row that stopped existing is caught rather than absorbed into a lower count;
and a row that is not named may not FAIL unless a `*=` says otherwise, so the rest of the leg still has to hold. A
mutation leg using the named form must name at least one FAIL, which is the same rule the count form has. All three
forms are evaluated by `tools/qa/control_assert.py`, which runs its own self-test inside the leg before it judges it.

## 10. An example cites a line so it can be read tonight, and a name so it can be found tomorrow
Every example in this file that cites a line also names the thing at that line - a function, a row id, a helper -
because the coordinate drifts and the name does not: the write-proof rule points at the F19-WIN1252 row and the
EOLBYTES helper rather than at a line in run_f01_f22.sh, and the restore example points at
`HotStore.restoredEncoding` and `Persist.Meta` rather than at a MainActivity line, which moved twice tonight. A
citation whose subject cannot be found again from what is written beside it is a dead citation, and keeping it alive
costs one noun.

## 11. A check that runs on a branch cannot see the merge
The F19-* control landed on 7482c2ddb verified with a zero-line diff against run 47719946143: the merged tree was
byte-identical to the tree that was certified. Main went red anyway. `tools/qa/ROW_INDEX.md` no longer matched the
scripts - 71 row lines had moved in `run_f01_f22.sh` and `f19_pair.inc.sh` since the index was last generated at
808e8a1, with no row id added or removed - and the run that certified the branch does not check the index, so a diff
against that run could not see one. The next landing, 044464c, carried its own zero-line diff and inherited the red
without seeing it. The lesson is not that the merge broke something: the branch was already stale before it landed, and
a branch check cannot catch that because the branch's own runs do not make it either. That is why `qa-host.yml` runs
`tools/qa/doc_rows_check.py` on main and not only on branches: the branch proves the rows can pass, main proves the tree
they landed in still agrees with itself. The general form is the one this file keeps arriving at - a green states what
was measured, never that the measurement still applies to the tree it is quoted about.

## 12. A tool's success message is not evidence that the change exists
A push that prints `Everything up-to-date` says the remote already had the ref, not that the commit you meant to make was
made: dev F's commit step failed without failing, the push reported up-to-date, and the branch log still showed the old
head. The evidence is the object, not the message - `git log -1 <ref>` printing the sha, a diff of zero lines against the
tree you claim, the artifact holding the row. Every check in this file that failed silently failed this way: something
reported success about work it had not done. Read the object, and when the tool cannot show it, the absence is the
finding.

## 13. A dump is not evidence until it is proved newer than the question
`uiautomator dump` writes `/sdcard/u.xml` and leaves the previous file in place when it fails, which is what happens right
after a restart while the app is still coming up. The row scripts here call it the same way - `dump() { adb shell
uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml"; }` - discarding the
command's output and its exit status, then reading the file. Measured on this tree: 49 scripts define that helper, 50
carry that line (the extra is `tap_text` in `run_f01_f22.sh`, which dumps inline), 0 check the exit status or the
resulting file, and 0 compare hashes. dev B's R-ENC-16LE-BOM-AFTER-RESTORE run hit it: two dumps that had to differ came back
byte-identical, and every post-restart row was certifying a screen from before the kill. Because the path is shared by
every script, a failed dump can return the previous row's screen too, which is the same defect with a longer memory. A
check must be able to show its evidence is not older than the question: prove the dump succeeded, or that the file
changed, or that the dump carries a value only the new screen has, before any row asserts on what is in it. The failure
this meets most often is not a stale file at all: across 56 dumps in five legs, every failure was a cold-start dump that
returned "null root node returned by UiTestAutomationBridge", exited 0 and wrote nothing, and every one of them recovered
by the third attempt. An empty file that exits 0 is the same defect with better manners - the row reads nothing and calls
it a screen.

A fresh dump is still not enough when the row asserts an absence, or a string that was already true before the action. A
row that says "no error dialog appeared" is making a claim about a screen it cannot prove was after the tap, and a row
that says "the tab is still open" passes on a tab that never closed. The verdict has to rest on a fact that could not
exist before the action: assert the transition (`2 -> 0` markers, `LF -> CRLF` in the status line, the dirty dot
appearing and then clearing), or conjoin a line the action itself writes - a logcat line with the action's own id, a
counter the app increments on that path - so the assertion and the proof of the action are the same observation. The
hardest case is a row whose correct behaviour leaves the screen identical across the action, such as a restart that
keeps the label it was supposed to keep: there is nothing on the screen to differ, so anchor on the process instead. The
pid plus field 22 of `/proc/<pid>/stat`, its start time in ticks since boot, cannot exist before the action and does not
come from the screen at all; read the pair before and after, and the row has proved it looked at the new process rather
than a screen that outlived the old one. Where none of this is possible, the row reports NO-SIGNAL and says which fact
it could not establish, rather than passing on a screen that would have looked the same without the feature.

A wait condition is a dump too, and this rule applies one layer up. `fresh()` in the row scripts waits for the editor by
grepping a dump for the state it expects. With a stale dump the wait is satisfied by the pre-restart screen, returns at
once, and hands the next three rows an app that has not booted - so a wait whose condition an older screen can satisfy is
not a wait. Prove the dump fresh first and only then look for the condition in it; the freshness proof comes before the
content check, never after it. If the condition is still absent when the bounded wait runs out, the row is NO-SIGNAL and
names the state it never saw, not green.

## 14. The verdict and the evidence come from the same measurement
A row reads a screen once and decides from that reading. When the evidence cell and the verdict are computed from separate
passes they can disagree, and the disagreement is invisible in the output: dev F's row printed "header x1 then x1" in its
cell - true - while the verdict predicate asked for two headers in a single dump and answered no. The row was red for the
predicate's reason, not the build's, and nothing a reader could see said so. So: read once, decide from that reading, and
print the fact the decision used. A cell assembled from a different pass than the predicate is not evidence for that
verdict. If the two can disagree, the disagreement is the finding, and the row reports it rather than either of its sides.

## 15. A patch that carries a whole file reverts what landed in that file
A patch cut before a merge and carrying a complete copy of a file overwrites whatever landed in that file since its
base. Applying it does not fail: `git apply` only refuses when the context lines have moved, so a clean apply says
nothing about whether it applies without deleting. The control-matrix patch was cut against 1ce47ebc and carried a
whole `qa-control-builds.yml`; dev F's merge then added a checkout step, a dump-helper self-test, an exit-code
annotation and a step that says which kind of red a run was, and landing that patch would have deleted all four along
with two matrix entries, silently. It was refused at line 70 - the luck of line offsets, not a check.

The procedure that does not have this failure: never ship a file wholesale in a patch. Start from the tip's file and
make anchored replacements, so the diff contains only the lines the change is about. Then check the two things a
reader of the hunk cannot see: the step list (`grep '^      - name:'`) and the `uses:` lines, both sides, must be
identical unless the change is about a step. A removed line that nobody meant to remove is invisible in a 139-line
deletion and obvious in a step list that no longer matches.

The general form: a check that cannot see its own subject passes. An apply that succeeds has checked context, not
intent, and the intent here was "change two blocks", not "restore this file to what it was three merges ago".

The sibling case is section 27: this rule is about a patch that DELETES what landed, that one is about a patch that
COLLIDES on what the tree can rebuild. Both end the same way - the patch carries only the lines the change is about.

## 16. A required count bounds from below, so a green does not state the split
`red:2` says at least one row failed and at least two passed. It does not say which rows, and it does not say six
failed. The terminal-text mutation leg came back green on `red:2` (run 47735191512, e316303) and that green is
compatible with the leg we meant - six text rows red, two controls passing - and equally compatible with a mutation
that redded one row while two unrelated rows passed. The number is a floor, and a floor cannot tell those apart.

`green:N` has the same shape from the other side: `green:8` says eight rows passed, and it is an equality only because
the leg's declared population is eight. A ninth row added and passing would still be green, and a row that stopped
existing would lower the count without lowering the expectation - which is why the builder refuses an entry that
states no number at all and why a green count of zero is refused.

The form that says the split is the named one: <!-- qa-quote: the same example string, kept as it appears in results.md -->`rows:R03-TABRENAME=PASS,R03-DELOPEN-SAY=MANUAL`<!-- /qa-quote -->. It carries two rules
a count cannot - a named row that never appears in results.md is a defect, so a row that stopped existing is caught
rather than absorbed into a lower count, and a row that is not named may not FAIL unless a `*=` says otherwise. A
mutation leg using it must name at least one FAIL, which is the count form's rule restated.

The general form: a floor is a statement about the rows that ran, never about the rows that should have. Read a green
count as "at least this much measured", and when the claim is about particular rows, name them.

## 17. An inverting row writes the opposite of what it measured
`python_lsp_rows.sh` on main is an inverting `row()`: under `LSP_OFF` a row that measured PASS is written
with `ok=0`, and a row that measured FAIL is written with `ok=1`. The reason was sound - the control build was meant to
show the rows flipping - and the effect is that with the mutation applied the seven rows fail, the inversion writes them
PASS, `results.md` comes back all PASS, and a green expectation sees no FAIL rows and passes. Run 47735199631 on
e316303 did exactly that: the LSP_OFF leg succeeded, and its success says the mutation reached the rows and the rows
reported the opposite.

A green leg is the one shape that cannot tell an inverted row from a passing one: both present as PASS, and the leg's
rule is "no FAIL and at least one PASS". Main's entry for that leg had no expect column, so that is the rule it was
judged by. What would have caught it is `red:1` over a `row()` that does not invert: with the inversion gone the
mutation reds seven rows and `red:1` is satisfied, and with the inversion in place no row reds and `red:1` fails with
"no row went red" - which is the honest verdict for a leg that proves nothing.

The general form: a row that transforms its own verdict is not measuring, and any leg whose rows can be written by the
code under test needs an expectation that fails when nothing reds. "No FAIL rows" is not a pass on a mutation leg; it
is the shape of a mutation leg that has lost its subject.

## 18. A smarter check is a regression until it is measured against the old one
`tools/qa/control_assert.py` replaced an inline `n_pass=$(grep -c '| PASS |' "$f")` that had been counting correctly for
weeks. The new reader built a dict keyed by row id and took the third cell as the status. On one file the old counter
returned 6 and the new reader returned 4: restore_enc writes two rows whose feature text quotes the app's own status
line (`'CP1252|CRLF'`), so the pipe split the row and the status was read as prose and counted as neither PASS nor
FAIL. It also folded two rows that share an id into one, and where the FAIL was written before the PASS the red row
disappeared - run 47738809788's eol-force-lf leg really did red one row and the new reader reported "no row went red".

That reader could manufacture a green as easily as a red, which is why it is worse than a false red: a FAIL written
before a PASS on one id leaves no trace in a dict. The old counter was right for a reason nobody had written down - it
never looked inside a cell.

The general form: replacing a check with a smarter check is a regression until the new one is run against the old one
on the same input, and the input to measure it on is the ugliest row in the repository rather than a table written to
suit the new code.

## 19. Before writing a second implementation, find the first one
The correct reader for this format was already in the tree. `tools/qa/ledger_collect.py` `parse_rows` takes the first
cell whose whole value is a verdict and returns a list, so a pipe inside a cell cannot shift the status and an id
written twice stays two rows. On one table carrying two pipes and a FAIL written before a PASS on one id, the
control_assert reader gave 7 data rows with PASS=5 and FAIL=0; `parse_rows` gave 8 with PASS=6, FAIL=1, MANUAL=1. Same
file, one directory away, and the cut added a worse reader beside it. `control_assert.py` even defined a first-cell
regex it never used.

The general form: two readers of the same format are a disagreement waiting for the night it matters. Find the one
that exists before writing another, and import it rather than copying it - a copy is a second reader with a delay.

## 20. A row script does not fail its own job on a FAIL row
Eleven row scripts ended with `if grep -q "| FAIL |" "$OUT/results.md"; then ...; exit 1; fi`, and a twelfth form of it
sat in `python_lsp_rows.sh` on the seam branch. On a green leg that line is redundant: `control_assert.py` already reds
a green leg that carries a FAIL row, and it reds it naming the row rather than grepping the file. On a mutation leg it
is fatal: the red row is the outcome the leg asks for, so the script kills its own job before the assert can judge
whether the red was the right red. Run 47741286641 measured it on both seam legs - the expect was present (`red:1`), the
mutation redded a row by design, the assert was satisfied, and the job went red anyway on "a row went red against this
build". The script's gate failed the leg, not the expect.

So the exit status says what the script measured and never what it judged:
    0  the rows ran. A FAIL row is a result, not an exit code.
    2  nothing was measured: NO-SIGNAL, INVALID, PRECONDITION, or a run with no PASS row at all.
    1  the install guard only, which fires before any row is measured and writes its own FAIL row for the assert.

The assert is the only judge of whether a red was the right red. `tools/qa/exit_gate_lint.py` keeps the exit from
coming back in a new script, and its self-test proves it can go red. The same rule reaches the local walk: W14-REGRESSION in
`gate_walk.sh` reads each regression script's ledger for a FAIL row instead of trusting its exit code, because after
this cut a script with a red row exits 0.

## 21. A mutation is in the build when the build's log says the tree carries it
A mutation leg proves a row can go red on the defect the mutation introduces, and its precondition is that the build
carries the mutated code. "git apply said the patch applied cleanly" is a statement about the diff, not about the tree
gradle compiles. Run 47741286641 is why this is a section: rename-half's patch applied at 03:17:33, `:app:compileDebugKotlin`
ran at 03:18:53, and PY4 still saved a fully renamed 236-byte file where `applyEdits(text, edits.take(1))` must leave
greet x2 and welcome x1 in 232. Every step in that order was right and the log still could not say what the build saw,
so neither leg's number could be written.

So the provenance step prints, before the build and from the working tree, the sha256 of every file a patch touches and
one grep per line the patch adds (`tools/qa/mutation_provenance.py`), and the step fails the leg when a construct the
patch adds is not in the tree. A leg whose log lacks that line proves nothing about its mutation, and a mutation that
targets a path the row never exercises is worth zero as a control however cleanly it applied.

## 22. A leg whose harness was missing has no count to report
The control legs read the editor's status line through a dump and write a row per property. When the emulator never
booted, or the app never printed that line, the leg ended with fewer rows than its expectation required and the report
said "4 of the 6 PASS rows this leg requires passed" - a sentence about the build, for a failure that never reached it.

The harness now says so in the table: `ENV-KVM` (the emulator is accelerated), `ENV-ADB` (adb answers and the device
finished booting), `ENV-APP` (the app starts and prints its status line), `ENV-SSHD` (the legs that drive the device
over ssh can reach it). Each is MANUAL with `PRECONDITION:` in the evidence, the shape a `resn` row already uses, so
none of them can be read as PASS.

One PRECONDITION row and the leg is refused: exit 2 from the tail, and `control_assert.py` will not count anything on
that table. That is deliberately stronger than treating the row as one row short. A count over rows that did not all
run is not a measurement - the denominator is unknown, so the numerator says nothing about the build, and the honest
report is that the leg was not judged. It also keeps a starved host from looking like a product shortfall: on a caret
miss dev E's leg reads "not judged" rather than "one short of eleven". The refusal is not over-strict; it is the only
reading of a partial table that is true.

The count is over app rows, and the line says so: a `green:6` leg that also wrote ENV-KVM and ENV-ADB prints
`PASS rows=6  harness rows=2`, because a floor satisfied by two harness rows is a floor that counted the instrument
instead of the measurement.

`ENV_SIM=nokvm|noadb|noapp|nosshd` makes one check fail on purpose, and the row names the simulation it honoured. A
leg where the variable was set and the row still reads PASS is a simulation that never reached the harness - the same
defect one level up, which is why the matrix's `precondition:ENV-NAME` kind requires the named row to be classed
PRECONDITION and not merely present. `tools/qa/mutations/env-guard-broken.patch` is that red leg, and since 2026-12-07 it is an entry rather than a
fixture: `f19_pair_rows.sh` with that patch and `ENV_SIM=nokvm`, expecting `precondition:ENV-KVM`. It is red on every
dispatch by design - on a healthy runner the broken guard lets the KVM check pass, no PRECONDITION row is written, and
the assert says "the simulation did not apply". Two things keep it honest. `mutation_provenance.py` fails the leg
before the build if the broken guard is not in the tree, because a leg whose mutation never arrived would otherwise
be satisfied by the precondition it exists to break. And the assert compares the honoured simulation against the guard
the entry exports: a PRECONDITION row no simulation produced is a starved host, and on a starved host the expectation
would be met for the host's reason.

The general form: when the instrument is missing, report the instrument. A verdict needs rows that all ran.

Four shapes of one failure have now been paid for in one night, and they are the same family - a check whose subject
it cannot reach. A selector matching a verdict cell no emitter writes (the allowance loop that read a column the
aggregate never filled). A check iterating over nothing and reporting success (a rule loop over an empty set). A
parser that only starts at a heading its producer never emits (`aggregate_counts.py` reading an aggregate table the
aggregate job never headed). And a row whose evidence file cannot contain the failure it is meant to report: apk-static
counted only `apk-check.txt`, so a red converter step would have printed PASS in the aggregate, and a missing
`converter-check.txt` counted as zero FAIL rather than one. When a row reads an evidence file, the question to ask is
whether that file could ever hold the failure - not whether the row passed.

## 22b. A run's subject is read from its own prep log, never from the dispatch order
Two qa-multi dispatches fired back to back are not created in the order they were sent: on 2026-12-08 two runs
dispatched seconds apart came back as #87 and #88 with the subjects the other way round, and the first report of them
had the ids swapped. A run id is not a label. So every run's subject is read from its own prep log's `SCRIPTS:` line,
and every gate entry is written from that line - `passing_run` is taken from the log that names the script, not from the
order the dispatches left. The same rule one level up is why `product_tree` exists: a pass attached to the wrong
subject is a false certification whether the subject is the script or the app.

## 22c. An entry's green comes from the run's ledger, not from the entry
`gate_entry_check.py` compared an entry with the tree - the bytes that ran, the product they ran against, the row set
they declared - and never read what the run recorded. A PASS entry over a run that exited 2 with three NO-SIGNAL rows
therefore checked out: the green was a function of what the entry said rather than of what the run did, and the failure
it could not catch is the one that matters most. An entry now carries the `rows` summary its run's results artifact
held, the check fetches that artifact from the run, and the two are compared. An artifact it cannot read refuses the
entry, because an entry whose evidence cannot be read is not evidence.

The summary is derived, not pasted. It began as a block copied out of `--print-ledger` and pasted into the entry, and a
block pasted into the wrong field is exactly the error a paste invites; the artifact is the source now, and a `rows`
block already in an entry is read and has to agree, because a stale claim is not a missing one.

A gap is recorded, not absorbed. When the run measured nothing on some rows the ledger names them, and the entry
carries the one thing a person still writes: `review_by`, the date the gap is looked at again. Every id in the ledger
has to be a row the script declared at `run_commit`, so the artifact and the script cannot disagree about which rows
exist. The summary counts those entries apart from the ones that answered every row and prints each gap with its ids
and its date: a named gap is a record, not a pass. An entry whose review date has passed stops holding, for a named gap
and for a deferral alike, because a date that never comes round is a decoration. Both shapes carry it, the first pass
and the `gate-same-rows` re-certification, because the shape that establishes a pass is the one that most needs to say
what its run measured.

## 23. A row proves it is on the subject before it measures
`openfix` pushes a fixture and opens it, and the app can answer that open by focusing a tab it restored instead of
reading the file. Run 47745004117: PY6C formatted PY6's 251-byte buffer while its own 141-byte fixture sat on disk, and
the row wrote FAIL - the product was redded for a harness that never got there. The app had done the right thing and
said so: `op=format result=empty` ("Nothing to format"), because the buffer it was handed was already formatted.

So the close is asserted and the subject is asserted, not assumed. `openfix` dumps after the restart, closes again if a
tab survived, and remembers the title it could not clear; then it compares the editor's own text, as the accessibility
dump carries it, against the bytes it pushed (`subject_of`). Either check failing makes the next row write
`NO-SIGNAL: <why>` instead of PASS or FAIL, and a NO-SIGNAL row is not counted as a pass.

The tab evidence cell keeps the `● ` marker the dump prints. That marker was stripped by the row's own `sed`, and it was
the one character that said the buffer was dirty; it is how the same harness red was read as a product finding twice.

`tools/qa/python_lsp_selftest.sh` carries the control: the real pair from that run (PY6's buffer against PY6C's
fixture) must return 0, the same buffer against its own fixture must return 1, a trailing-newline-only difference must
return 1, and a `res` call with no subject must write a NO-SIGNAL row that is not a FAIL and not a pass.

The general form: a row that cannot see its subject reports that, and a product is never redded for a harness that did
not get there. This is GATE 22's reading one level down - report the instrument, not the build.
## 24. What an expectation means, in one place
An entry in `control_matrix.py` states what its leg must produce, and the forms are not readable from their names. This
is the definition, and the one that has already been given wrong to agents once tonight: **the number after `red:`
counts PASS rows, not FAIL rows.**

- `green:N` - at least N rows PASS and no row FAILs. A leg with no PASS row reds: nothing measured.
- `red:N` - at least one row FAILs **and** at least N rows still PASS. Both directions in one ledger: the FAIL proves
  the mutation reached the row, the PASS proves the rest of the build still works. `red:1` is therefore the ordinary
  mutation leg, not "one row may fail".
- `red:0` - at least one row FAILs and **no** measured row may pass. It is not "a minimum of zero PASS rows", which
  would be a weaker `red:1`; it is the shape of a leg whose only other row is MANUAL, and it still reds when nothing
  failed ("no row went red - the mutation did not reach the row").
- `rows:A=PASS,B=FAIL[,*=STATUS]` - named rows with the status each must have. A named row the run never writes is a
  defect (a row that stopped existing), and an unnamed row may not FAIL unless the wildcard says otherwise.
- `precondition:ENV-NAME` - ENV-NAME is present and classed PRECONDITION, the leg carries no app rows at all, and the
  simulation the row honoured is the one the entry exports.
- `refused:ENV-NAME:<sentence>` - the leg exists to be refused, and it must be refused with that sentence. The
  precondition expectation above is evaluated first; this form is green only when that check fails for the reason the
  entry names. It exists because a leg that can never be green inside a suite that has to signal is the blindness the
  twelve-script cut removed, one level up: `precondition:ENV-KVM` was the right statement of what the broken-guard
  leg proves and the wrong statement of what a dispatch should conclude. A refusal for any other reason reds it, so
  "the gate stopped refusing" and "the gate refused something else" are different failures and neither is a pass.

The counts are over app rows; `ENV-` harness rows are printed beside them as `harness rows=N` and never satisfy a
floor. A NO-SIGNAL row reds a red leg outright, because a row that measured nothing cannot be part of the proof that
the mutation reached anything.

## Running it
    tools/qa/gate_walk.sh app-debug.apk gate-out      # walk + gap rows + full regression, fails on any FAIL
    GATE_SCRIPTS="bracket_rows.sh pty_rows.sh" tools/qa/gate_walk.sh app-debug.apk out   # narrower set, for a fix
A green gate means: zero FAIL rows, every walk frame present, and every prior row script green on that build.


## 22. A total is read from a column, never counted from the text
A verdict number comes from the aggregate table's columns. Counting the words PASS, MANUAL or FAIL in the ledger text
is not the same number and cannot be made to be: evidence cells talk about verdicts constantly - "14 checks PASS, 0
FAIL (expect 0)", "PASS count 1 (expect 1)", "a missing line is a FAIL" - so a token count over gate 48127541267 read
191 PASS and 42 MANUAL where the table says 185 and 37, and those figures went into a report before anyone opened the
table. Counting rows is not it either: a merged document can carry the same row twice, so a flat row count read 186
there.

`tools/qa/aggregate_counts.py` prints the table's totals, derives the same five row columns from each job's own
results.md through `ledger_collect.parse_rows` (the parser the aggregate's rows come from, so there is one rule for
what a row is), and exits red when a job's ledger disagrees or a job the table counts has no ledger. Its self-test
holds the three shapes that beat the token count, and it goes red when its own column read is sabotaged - otherwise it
is decoration. NO-CONTROL and NO-SIGNAL are counted from their own markers on MANUAL rows and cross-checked like the
row columns above, because both are subsets of MANUAL that were once invisible: on that gate the table said NO-CONTROL
4 where the ledgers said 3, because the column counted either marker. ALLOW alone is printed and not cross-checked - it
counts the scripts' own `# no-signal allowed:` declarations, which no ledger carries, so a checker that guessed at it
would be inventing a rule.

This is the same family as the row-level findings in sections 1, 14 and 17: a row that cannot fail, a verdict that
cannot tell its two states apart, and a total that cannot be traced to a column all read as evidence while measuring
nothing.


The fourth shape, and it is the one that survived longest: **a total that hides one verdict inside another.** Gate
48127541267's table read `NO-SIGNAL 0` and `NO-CONTROL 4`; the ledgers said `NO-SIGNAL 1` and `NO-CONTROL 3`. The
aggregate's NO-CONTROL column counted every MANUAL row whose text mentioned either marker, so a `resn()` row - MANUAL
with a `NO-SIGNAL:` marker - landed in NO-CONTROL and the NO-SIGNAL column stayed 0. A cert line that reads zero while
rows are saying "NO-SIGNAL" is worse than a missing column, because it reads as "nothing was unmeasurable". Each marker
now has its own count, printed beside the MANUAL total it is a subset of, and `aggregate_counts.py` reds when a job's
ledger and the table disagree about either. The row that carried a marker it had not earned - a precondition that HELD
and still wrote `NO-SIGNAL:` - was fixed in `bracket_rows.sh` in the same commit: a marker that is always on says
nothing, and it was the reason the two columns disagreed in the first place.


## 25. An entry certifies what its run recorded, and a missing entry is a red
`tools/qa/gate_entry_check.py` compares each entry in `gate_entry.json` against the run it cites, not against what the
entry says about that run. It reads the rows job's own `results.md` out of the run's `results-<script>` artifact, and it
refuses the entry when that ledger carries a FAIL row, an INVALID or PRECONDITION row, or a NO-SIGNAL row the entry does
not declare - naming the script, the run and the row id, because those are what somebody has to open. An artifact that
cannot be read is refused as well: an entry whose evidence cannot be read is not evidence. The row counts are derived
from that artifact rather than pasted into the entry, so a summary that disagrees with the ledger is a stale claim and
not a second opinion.

A named gap is not a pass. A NO-SIGNAL row may be declared, with the ids the artifact itself holds and a `review_by`
date after the entry's own date; the step then prints it as `gap: <script> - <ids> did not answer in run <n>; review by
<date>` and keeps it out of the passed-with-no-gap count. A `review_by` that has passed reds the step, because a date
nobody reaches is a deleted row with extra steps.

THE ENTRY FILE IS COMPLETE OR THE STEP IS RED. Every script the gate runs must have an entry - a pass, or a deferral
with the run that showed the row cannot be driven - and the step counts the ones that have none and exits red for them.
So a red gate cannot be greened by deleting a line from `gate_entry.json`: the line is the only thing that says the
member was ever accounted for, and its absence is the finding.

`landscape_rows.sh` and `fold_rows.sh` are the scripts the gate does not run, so they have no entry here and their
absence is not that red: they run in their own jobs (`qa-landscape.yml`, and `qa-gate.yml`'s second emulator), and their
evidence lives in those runs and is certified in `CERTIFICATE.md` - the tree column's rows are certified there, under the
ids `landscape_rows.sh` emits from its geometry suffix, and never in `gate_entry.json`, so a reader looking for them should
not go to the entry file.

A GATE RUN AND A SOLO DO NOT CERTIFY THE SAME WAY, and a member can be certifiable by one and not the other. The gate
mints an entry from the run's own build-guard record - it never reads the ledger's `Tested build:` line - so any member
can be gate-certified whether or not its ledger names its apk. A solo run is merged by `qa-multi.yml`, which refuses a
ledger that carries no `Tested build:` line (or one that reads "product unknown", meaning the job was not given
`QA_PRODUCT_SHA`), so a member that does not source `lib/provenance.inc.sh` cannot be certified by a solo at all: it
reaches the end of a green solo with no entry to write from it. pal_rail_rows.sh was in exactly that state on 2026-12-17 -
three rows, three PASS, and no entry possible - and `provenance_gap_check.py` counts the rest (30 row scripts on that
date). The asymmetry is why a member with no provenance line is not a red on a gate run: it is a dead end one route over.

THE RUN THAT MINTS A BLOCK IS RED ON STALENESS BY CONSTRUCTION, and that is the shape rather than a fault. gate-entry-post
reds on the very entries the block commit is about to fix, so the first run after a script moves can never be green: it
produces the blocks and it is red on the move. The second run, on the commit that carries the blocks, is the green one. So
"dispatch it again when it is green" is not a condition anyone can meet - the blocks come from the red run, and withholding
them because the run was red is what leaves a tip stale with no route forward. The exception is a block that has to come
from a solo: that one is green on its own run, because a solo mints from its own ledger and nothing else in it is stale.

`entry_fields_check` USED TO BE THE SECOND RED ON THE SAME BYTES, and it is not any more. It ran from `host_all.py` at the
top of the graph, so the first run after a gate member's script moved carried two reds about one move - the staleness
verdict, which mints the block, and a field check judging entries the same run then re-certified, which could never pass
and taught nothing. 6384bd3d moved it: gate-entry-post writes the blocks with `gate_entry_block.py --write` and then runs
the field check against the refreshed entries, so the only red left on a minting run is the staleness verdict that names
the work. The check is not relaxed by the move - it still refuses an entry naming bytes the tree does not have - and its
self-test stays in `host_all.py`, because a refusal nothing proves locally is a refusal nobody has.

The rule was exercised in both directions before it landed, through `--ledger-dir` with the ledger as the only variable:
all-PASS ledgers green; one FAIL row red, naming script, run and id; an undeclared NO-SIGNAL red; a declared gap green
and printed as a gap; the same gap with a passed `review_by` red; a missing `results.md` red. A check that has only ever
been seen green is the family this file is about.

## 26. A check carries a case that reds when it stops looking

Every check carries at least one case that fails when the check stops looking, and that case is built by putting the
defect back in the tree and reading the red - not by writing a fixture that agrees with the check. A fixture written by
the same person from the same reading of the same shape agrees with the check by construction: it proves the check runs,
not that it sees. The two are different questions and only the second one is worth a check.

SIX IN ONE DAY, 2026-12-25, each green while blind in its own way:

- a census that reported 45 sites and had lost one of the two it was built to find, because the pattern required the
  status argument to start with the value and the value sat inside a command substitution;
- a ratchet whose green line printed "on budget" with no ceiling, so a list five inside it and a list eight over it read
  the same, and a reader ordered five conversions for a debt of two;
- a mutation walk killed at the wall that printed no summary, so 35 subjects measured and 139 measured were both silence;
- an arity check green on a call that passed a sentence in a slot its emitter never reads, so the row abstained and could
  not say why - and whose first three cuts of the new rule were each green on a tree they had not looked at;
- a body-drift run whose "new" count nobody could read;
- an emit-cost ratchet red at 3.75s against an accepted 1.25s on a box that could not say whether the code or the machine
  was slow - the reading now carries a control measured on the same box at the same moment and the budget is scaled by
  it, so the same number is a regression on the box that accepted it and the weather on a box three times slower.

A CHECK THAT HAS ONLY EVER BEEN SEEN GREEN IS THE FAMILY. The test is mechanical: introduce the defect the check exists
for, run the check, and require a red that names the line; then remove it and require the green back. A check whose
self-test builds its own input can pass that test and still be blind, because the input is the author's belief about the
shape. The tree is the only fixture that does not share the author's reading.

WHERE THIS BITES HARDEST IS A WIDENED RULE. When a check learns to see more, the new case must be the old defect, not a
sample of the new pattern: the three failed cuts above were all found by putting the original defect back, and none of
them by the case written alongside the rule.

## 27. A patch ships what the derivation does not produce

A row patch changes the emission counts, so it also rewrites the two count lines in QA_MATRIX's ROW COUNTS block and the
coordinate blocks in ROW_INDEX. Carrying them collides with everything: every other row patch writes those same lines,
and any move on main that adds or removes a row writes them again. Two series on 2026-12-29 stopped on exactly that, and
neither collision was a disagreement about a claim - it was two sets of numbers on the same two lines, and a merge of
numbers is not a merge of claims.

The tables are a function of the tree, so the copy in the patch is redundant, and it is the only part that collides.
Measured on 2026-12-29: two commits touching `completion_ime_rows.sh`, applied to a clean 861cc7e4 as code diffs only,
with `derived_tables.sh --stage` run at each commit, produced trees 53deb1e6 and 7d51b9b2 - byte-identical to the same
two commits carrying the tables. The patch was re-cut with the row script alone, and the landing regenerates its way to
the same tree.

QA_MATRIX is mixed, so this is a rule about hunks, not about files. Its ROW COUNTS block is generated and `--stage`
rewrites it; the claims elsewhere in the file are authored, `--stage` does not produce them, and stripping one of those
made step_map red in the gate series. So a patch ships what the derivation does not produce and the landing regenerates
the rest: a patch whose only table change is counts strips them, and a patch whose table change is a claim carries it. A
claim in a generated file is never hand-merged - if it conflicts, the patch is re-cut on the tip.

The check that holds at both ends is the same one the hooks run: `derived_tables.sh --check` must be current at every
commit of a series whether the tables travel or not. A series landed code-only therefore cannot leave a stale index
behind, because the pre-commit hook would refuse it.

## Hand-run checks: nine scripts no leg runs

A green gate says nothing about a check the gate never runs. Nine scripts in `tools/qa` are in that position: for each
one, no file under `.github/workflows` names it, `host_all.py` does not run it, and this file never mentioned it, so a
reader of the definition could not tell it exists and a green run could be read as covering it. They are NOT workflow
steps, and naming them here does not make them one: no leg dispatches any of them, and the gate's verdict is unchanged
by this list.

NINE IS NOT A TOTAL. The list is the nine this file was found not to mention, checked one script at a time; a sweep for
"in no workflow and not in `host_all.py`" returns sixty-three files, most of them libraries, asserts and one-off probes
that are named from inside a script rather than from a leg. So read the table as "these nine exist and nothing here
said so", not as the population of hand-run checks. Two more hand-run scripts were already named above, which is how
the nine were found: `f19_pair_rows.sh` (rule 22, the `ENV_SIM=nokvm` fixture) and `python_lsp_rows.sh` (rules 9, 17
and 20).

| script | what it answers | how it is run |
|---|---|---|
| `arabic_ime_probe.sh` | whether a device row can type Arabic through the soft keyboard at all, and which input method would carry it | by hand, on a runner with a device |
| `derived_tables.sh` | regenerates the derived tables, or refuses when they are stale - the one place both hooks call | by hand, and from the hooks that need it |
| `fling_probe.sh` | scroll gestures against a build that logs every scroll change (kp-fling-probe); diagnostic, not a gate | by hand, against that build |
| `ime_dbg.sh` | one completion-popup frame per theme, selected and unselected, for the contrast question (kp-popup-contrast) | by hand, and its frames are judged by eye |
| `popup_themes.sh` | the same question as `ime_dbg.sh`: a popup frame per theme, both row states | by hand, frames judged by eye |
| `r03_tab_rows.sh` | the tab clauses of its own row set, which the disk rows cannot see | by hand, rows read from its own `results.md` |
| `r05_copy_rows.sh` | whether the terminal copy-mode selection reaches the system clipboard | by hand; it is also the control leg for its own row set |
| `r11a_hunk_control_rows.sh` | its row set against the control build, where `stageHunks` stages the whole file, so the feature rows must come back red | by hand, with that build installed |
| `viewer_fit.py` | whether the big read-only viewer's last row clears its footer, read from a ui dump | by hand, on a dump somebody captured |

A script run by hand is not exempt from the rules above: its rows carry the same evidence and verdict rules as any
other row when somebody does read them, and a row nobody ran is not a NO-SIGNAL row - nothing was declared, so there is
nothing to declare against.


## The checks a changed driver must pass

A row driver is read by checks that were not in mind when it was written. Three of them refused the same patch on
2026-12-19, one after another, because each was run only when prepush ran it: a sourced lib called a function the driver
did not define (`lib_closure_check`), the driver parsed nodes with a pattern that stops at the first `>` inside an
attribute (`window_lint`'s ratchet), and it took the first of several candidates with nothing refusing the choice
(`first_of_many_check`). None was a product finding and all three were real. The set below is what reads a driver; run it
before sending one rather than after the integrator's prepush finds them one at a time. `prepush.py` runs the whole
registry in `host_all.py`'s `CHECKS`, and every check here is in it except the three named at the end, which run in their own jobs.

| check | what it catches in a driver |
| --- | --- |
| `lib_closure_check.py` | a sourced lib calls a function the driver's closure does not define - `ready.inc.sh` needs `ctrl`/`txt`, `row_cells.inc.sh` needs `alive` |
| `window_lint.py` | a crash or liveness read outside its own row's window, and a node parse that stops at the first `>` inside an attribute (the ratchet in `node_reader_baseline.txt`) |
| `first_of_many_check.py` | a listing piped into `head -1` with nothing refusing a second candidate; `lib/pick.inc.sh`'s `pick_one` is the refusal |
| `evidence_cell_lint.py` | a row whose evidence cell names no artifact |
| `declaration_check.py` | two readers of one Checks cell disagreeing |
| `helper_defs_check.py` | a helper called but never defined, or defined twice |
| `emitter_guard_check.py` | a private `res`/`resm`/`resn` copy missing half the library's predicate |
| `emitter_args_check.py`, `emitter_shadow_check.py` | an emitter called with the wrong argument count, or shadowed by a local definition |
| `verdict_arg_check.py`, `verdict_expr_check.py` | a verdict call whose argument is wrong, and a command substitution in command position |
| `exit_gate_lint.py` | a script that exits on a FAIL row, and a new ledger script that is not declared in its `DECLARED` list |
| `ref_lint.py`, `row_dup_check.py` | a row id cited that no script declares, and one id written twice in a ledger |
| `fresh_def_lint.py`, `plain_copies_check.py` | a second copy of `fresh()`, and a copied block that should be an include |
| `fixture_lint.py`, `dump_anchor_lint.py` | a fixture that invents a device fact, and a pattern anchored against a raw dump |
| `unassigned_reads_check.py`, `env_reads_check.py` | an env var read that nothing assigns, and a workflow that maps a knob a script reads |
| `provenance_gap_check.py`, `anr_setup_check.py` | a row script that cannot name its build, and a script that launches the app without the ANR suppression |
| `reader_lint.py` | a screen reader that disagrees with a pinned dump |
| `allowance_check.py`, `allowance_entry_check.py` | a NO-SIGNAL row with no live declaration, or a declaration with no reason or date |
| `row_population_check.py` | the ledger's population against what the script declares, including the rows a sourced include writes |
| `wf_lint.py`, `matrix_counts.py` | a script no workflow runs, and an id no feature row names |
| `doc_rows_check.py`, `doc_citations.py`, `index_stage.sh --check` | a stale row index or coordinates block, and a doc citing a line that does not say that |
| `lib_entries_check.py` | a commit touching `tools/qa` that does not say how many gate entries it moves |
| not `host_all` subjects: `control_matrix.py --self-test`, `control_legs_check.py`, `env_reads_check.py` | a control leg whose patch no longer applies or whose rows the script does not declare; a workflow mapping a knob |

**PATCH HYGIENE: EVERY RULE BELOW IS A PATCH THAT DIED ON 23 DECEMBER.** They are consulted at the same moment as the
gate rules, which is why they live here and not in a file of their own - a rule in a second place is a rule that gets
skipped at the moment it matters.

1. **Cut from a clean `git worktree` at live main**, never from a working tree that has been used for other work. A patch
   cut from a dirty tree carries somebody else's uncommitted edits as context, and its pre-image is a tree that never
   existed: one patch tonight could not be applied anywhere and its own hunk held commentary from a change nobody had
   committed.
2. **Run `git status --porcelain` before `format-patch`**, so an uncommitted edit cannot become somebody else's context.
3. **`git am` the result on a second clean worktree at the same tip**, and quote `git rev-parse HEAD` **from that command**
   rather than a sha read earlier in the session.
4. **After `git worktree add`, print `git rev-parse --short HEAD` from inside the new worktree and treat a mismatch as a
   stop, not a warning.** A refused `add` leaves the path uncreated, and a `cd` that is not chained to its success leaves
   you in whatever clone you were already in - two `git am` calls tonight ran in a stale clone and wrote nothing, and
   only the printed tree sha said so.
5. **A patch whose base is not the live tip is re-cut the moment its base is superseded**, and never left in a queue
   behind a commit that might be withdrawn.
6. **A patch's base is the queue in front of it, not just the commit it applies to.** Two patches were each independent of
   main and collided with each other in one function; both orders failed and `git am -3` merged neither.
7. **An independence claim names the file and the function it touches**, so whoever holds the queue can check the overlap
   without reasoning about context lines. "Does not care whether X lands before or after it" is true about main and
   false about the queue, and it reads the same either way.
8. **When a patch will not apply, read the message that sent it before theorising about why.** An explanation that fits
   every symptom is not evidence that it is the explanation: two of us diagnosed a dirty tree from two facts a dirty
   tree explains perfectly, and the real cause was a stacked patch that had outlived its base - which the message that
   delivered it had said outright.
9. **`git am` RE-COMMITS WITH THE APPLIER'S GIT CONFIG**, so the landed commit's committer is whoever ran the apply
   and not whoever wrote the patch. A worktree with no identity configured produced `committer=Instinct Agent
   <agent@instinct.com>` and `commit_identity_check.py` refused it: "committer name is 'Instinct Agent', must be
   'Mostafa Ashry'". The patch's own commit had both correct and the apply destroyed the committer. **Set
   `GIT_COMMITTER_NAME` and `GIT_COMMITTER_EMAIL` explicitly when applying a patch.**
10. **AND A REFUSAL FOR AN ENVIRONMENT REASON MUST BE DISTINGUISHABLE FROM ONE FOR A CONTENT REASON, FROM ITS MESSAGE
   ALONE.** `commit_identity_check`'s message names the wrong committer and not where it came from, so it reads as
   content and sends the reader to their git config, which is correct. A message saying "the committer is X, which
   usually means the patch was applied without `GIT_COMMITTER_NAME` set" would have cost nothing to diagnose.
11. **A REBASE CAN REPORT SUCCESS AND PRODUCE A BRANCH CARRYING NONE OF THE WORK.** `git rebase <target>` printed
   `Successfully rebased` and left the branch ON the target with all three commits dropped: nothing errored, nothing
   warned, and the only thing that caught it was reading the tree afterwards - `7719cc4a` where the batch's tree should
   have been `82263530`. So the rule is not "rebases can conflict": **after any rebase read `git rev-parse HEAD` and the
   tree, and treat a tip equal to the rebase target as a stop - it means the commits were dropped, not applied.**
   Rebuild from the patches rather than recovering the branch, because a branch you repaired is a branch whose history
   you cannot describe.

12. **A CLAUSE WHOSE SUBJECT THE HARNESS CREATED IS A CONTROL, AND A CONTROL MUST SAY SO OR IT IS READ AS A VERDICT.**
   `apk-static` asserted that a name appears in a test and called that the conversion being reachable: a name in a test
   proves the conversion is reachable from a test, not that the test asserts it. `BRACKET-FIXTURE` grepped the device
   copy it had pushed itself, and `AR-SAVE-ARABIC` compared the screen against its own fixture - three clauses that pass
   whatever the product does. So when a sentence's subject is a file, string or value the row itself wrote, the sentence
   says so and says what it cannot conclude; otherwise its green is a green about the harness wearing a product's name.

13. **A MUTATION WHOSE CLAIM IS "EVERY LINE MATCHING X" IS RE-CUT IN THE SAME COMMIT THAT ADDS A LINE MATCHING X.**
   `logtag-off.patch` claims to silence every `Log.*("KeyPort")` line and the coverage check is what proves the claim
   is still whole: `168 line(s) match before the apply, 2 survive it`. The two survivors were the diagnostic lines
   `0038` and `0039` had just added, so the mutation covered 168 of 170 and the red it produced proved less than the
   entry says. Nothing else in the tree notices, because the mutation still reds - it just reds about less. Written as
   the general shape rather than as "remember to re-cut logtag-off", because there will be other mutations of it.
14. **WRITE A PATCH TO `/tmp` AND COPY IT; NEVER `git diff >` ONTO THE FILE THE PATCH IS ABOUT.** A diff of a file
   written onto itself writes a hunk onto itself, and the result applies and means nothing. The same applies to
   `git format-patch -o` into a directory that holds the file being changed.

15. **A PR BRANCH FORKS FROM THE CURRENT MAIN TIP, AND A BRANCH THAT DOES NOT IS REBUILT, NOT REBASED.** PR #63 was
   branched from `342e7275`, before the date fix landed: its tree still carried the fifty `node_reader` entries dated
   2026-12-23, so `evidence windows` was red on the branch and `prepush` refused with "this push carries 1 red(s) that
   are red at the base as well, and the commit does not name them: evidence windows". It also could not fast-forward
   onto main, because it did not descend from it, and the only way in would have been a rebase plus a force-push, which
   is not allowed - the five commits were cherry-picked onto the new main as a second PR. So the checkable part is the
   fork point, not the symptom: before opening a PR, `git merge-base --is-ancestor origin/main HEAD`, and a branch that
   fails is rebuilt from its patches.

16. **A COMMIT THAT ADDS A `Log.*("KeyPort")` LINE RE-CUTS `logtag-off.patch` IN THE SAME COMMIT, ANYWHERE IN THE TREE.**
   The mutation silences every tagged line, so its coverage is a claim about the whole tree - and its hunks are a static
   diff, which no glob can generate. It fired three times tonight: twice on `MainActivity.kt`, where a narrow `ide/*.kt`
   glob happened to cover it, and the third on `KpCompletionWindow.kt` and `EditorAutoCompletion.java` under
   `sora-editor`, where it did not, leaving `2 line(s) still match` after the apply. The declaration in
   `mutation_coverage.txt` is already whole-tree (an empty root means the whole tree; its comment records the 2026-12-23
   sora-editor omission), so the check REDS on a missing hunk - what it cannot do is produce one. So the checkable form
   is: re-cut in the same commit, and verify `left=0` after the substitution across the whole tree, not a directory.

17. **A ROW MUST NOT JUDGE A STATE THE HARNESS ITSELF CREATED.** Two instances in one night, and they are one class.
   `ACCEPT-ROTATE-POPUP` requires the layout change to hide the completion popup, and by the time it rotated the popup had
   already been dismissed - the log carries `popup-pos` then `popup-hide n=4 reason=unspecified` a tenth of a second later -
   so the row reported the product failing to hide something the run had removed. And the four `GAP-FS-PORT` rows needed a
   project row in the explorer drawer while no portrait dump in that block had the drawer open at all: `fs-dp.xml` holds the
   terminal's banner, the Allow link and the header and no tree node, and `gd-0.xml` - dumped right after the block tapped
   `Files` - holds no sidebar node. Both read as product failures and neither is one. So: when a row's subject depends on a
   state the script produced - a dismissed popup, a drawer it never opened, a grant it denied on purpose - the row either
   measures in the state that HAS the subject, or it writes NO-SIGNAL naming the state that was missing. The test is the
   same one rule 12 uses: could this state have been there before the harness made it? If the answer is no, the row's red
   is a fact about the script. The failure mode is not the red - it is that the row's sentence still reads like a verdict,
   and the next reader spends a night on the product instead of on the guard.

**RUN THE GATES FROM THE REPO ROOT.** Four of them resolve their paths relative to the working directory - `dupdef`,
`evidence_cell_lint`, `ref_lint` and `keycode_check` - so from inside `tools/qa` they report defects that do not exist,
and from the root all four are clean. `prepush.py` runs every subject with `cwd=root` and `qa-host.yml` invokes
`host_all.py` from the checkout root, so no automated path is affected; the trap is a manual run. The one `cd` in a
workflow is `qa-full-gate.yml`'s `cd tools/qa && python3 doc_rows_check.py`, and it is deliberate: that check has no
subprocess and its default paths are relative to itself.

**AND A BASELINE THAT SHRINKS IS A RED, ON PURPOSE, WITH THE FIX IN THE MESSAGE.** `keycode_check` reds both when a bare
literal appears and when a baseline entry no longer exists, and the second one prints *"the debt shrank, so drop the
line"*. That is not a ratchet punishing the fix: an entry for a finding that is gone describes a tree that is not there,
and a stale entry is the same failure as a missing one - it claims something is wrong that is not. Two baselines were
pruned for exactly this tonight (`helper_targets_baseline.txt`, `judging_baseline.txt`), five entries each. **A shrink
reds until the line is dropped, and the line is the whole edit.**

**A CHECK PRINTS ITS POPULATION WITH ITS COUNT, OR IT IS A GREEN NOBODY CAN SIZE.** Every subject above names how
many things it looked at - 225 scripts, 174 scripts, 42 patches, 51 rows - because a count of findings over a population
of zero is indistinguishable from a clean tree. The case that taught it is `lib_entries_check.py`, whose default range in
a clone whose HEAD is main holds no commit: it printed `0 finding(s) in origin/main..HEAD` and that read as clean while
nothing had been judged. **An empty population is printed as an empty population, never as a zero.** A check that cannot
say how many things it read has not said whether it read anything.

## 6. A reader that matches too precisely reports a product absence

Three rows in one week failed on their own instrument and each one read, at first, as a product defect:

- five scripts whose every wait waited zero seconds, so a row measured a screen that had not changed yet;
- a tab guard that looked once and concluded the tab was gone;
- the markdown preview control, which grepped `text="# Heading"` exactly while the editor published the whole buffer
  in a single accessibility node. The status line in the same dump read `Ln 10, Col 25`, so the fixture was on screen,
  and four rows reported zero. The substring grep in the same row found its node.

The rule that follows: a presence check has to match the way the source publishes its text - a substring, not an exact
node - and a row whose absence would be read as a verdict about the product has to print what it actually saw (the
first nodes, the counts, the window it looked at) so that a reader can tell "the app did not do this" from "the
instrument could not see it". An instrument that is blind and a product that is broken produce the same zero, and the
row is the only place that difference can be recorded.

<!-- BEGIN ROW COORDINATES: generated by tools/qa/doc_citations.py, do not edit by hand -->
- ACCEPT-ROTATE-POPUP: merged_flip_rows.sh:677, merged_flip_rows.sh:679, merged_flip_rows.sh:684
- AR-SAVE-ARABIC: arabic_ime_rows.sh:454
- BRACKET-FIXTURE: bracket_rows.sh:247
- ENV-ADB: lib/env_precondition.inc.sh:104
- ENV-APP: lib/env_precondition.inc.sh:123
- ENV-KVM: lib/env_precondition.inc.sh:77
- ENV-SSHD: lib/env_precondition.inc.sh:193
- F06-FOCUS: run_f01_f22.sh:1042
- F07-SFTP-SAVE: run_f01_f22.sh:1658
- F12-REMOTE-CRLF: run_f01_f22.sh:1675
- F12-REMOTE-END: run_f01_f22.sh:1665
- F12-REMOTE-TYPE: run_f01_f22.sh:1671
- F19-WIN1252: run_f01_f22.sh:2007
- GIT-WRAP-PERF: split_rows.sh:384, split_rows.sh:386
- PY4: python_lsp_rows.sh:589
- PY6: python_lsp_rows.sh:626
- PY6C: python_lsp_rows.sh:643, python_lsp_selftest.sh:150, python_lsp_selftest.sh:154
- R-ENC-16LE-BOM-AFTER-RESTORE: restore_enc_rows.sh:514, restore_enc_rows.sh:519, restore_enc_rows.sh:525, restore_enc_rows.sh:528, restore_enc_rows.sh:547, restore_enc_rows.sh:550, restore_enc_rows.sh:553, restore_enc_rows.sh:556, restore_enc_rows.sh:607, restore_enc_rows.sh:609, restore_enc_rows.sh:614, restore_enc_rows.sh:616
- R09-REPLACE: run_f01_f22.sh:2428
- TREE: run_f01_f22.sh:2515, run_f01_f22.sh:2545
- W14-REGRESSION: gate_walk.sh:432
<!-- END ROW COORDINATES -->
