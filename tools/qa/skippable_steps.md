# Steps that can be skipped by an earlier failure in the same job

A step with no `if: always()` is skipped when a step above it in the same job fails. A skipped check is
indistinguishable from a check that passed: the job is red for the other reason, and nobody learns that this check did
not measure a tree. That is the shape that hid `env_reads_check` for weeks - it sat in the `gate-entry` job below the
step that reads the entries, so every run with a stale entry skipped it, and run 51877193959 is the proof (step 3 red,
env_reads skipped, nothing saying so).

**THE RULE, and it is the only one here.** A skip is ACCEPTABLE when the step before it is what prepares the thing the
check measures - a checkout, a build, an APK download, a mutation, a cache the check reads. It is NOT ACCEPTABLE when the
step before it is itself a check: then the two measure independent things and one hides the other.


**The count is not kept here any more.** `tools/qa/skippable_steps_check.py` finds the population in the workflows on
every push (it is in `host_all.CHECKS`), prints the number, and reds when a step lands behind another check without
`if: always()`. The steps still behind one are carried, one per line with a reason, in
`tools/qa/skippable_steps_baseline.txt`, and that list may only SHRINK: a step that gains `if: always()` makes its line
stale and reds, so a fix cannot go unnoticed either. Run `python3 tools/qa/skippable_steps_check.py --report` for the
current populations. The last printed line, measured at tree 6bb9f629 with every fix in:

    skippable steps: 27 step(s) carry a checker and no if: always(): 0 behind another check (0 carried as debt),
    27 behind a step that prepares what they measure

Zero is the number this file was written to reach, and the baseline is now header-only, so the next step that lands
behind another check reds on the first run instead of joining a list. The 27 that remain are checks with a checkout, a
build or a download above them, which is the one skip the rule allows.

The four are the ones the next two patches move (qa-ledger's guard, and qa-multi's drift check with the
continue-on-error writer behind it, which is a finding about the checker rather than about the workflow). When the
baseline is empty the next step that lands behind another check reds on the first run instead of joining a list.

What this file still owns is the RULE, and the two runs that taught it: run 51877193959 (env_reads_check skipped behind
a stale-entry step) and run 51894428011 (the aggregate step skipped behind the evidence-token check, so the run page
showed a red aggregate that had read no job's result). Both were fixed by moving the check or giving it `if: always()`;
neither would have been noticed from the job states.
