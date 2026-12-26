# Steps that can be skipped by an earlier failure in the same job

A step with no `if: always()` is skipped when a step above it in the same job fails. A skipped check is
indistinguishable from a check that passed: the job is red for the other reason, and nobody learns that this check did
not measure a tree. That is the shape that hid `env_reads_check` for weeks - it sat in the `gate-entry` job below the
step that reads the entries, so every run with a stale entry skipped it, and run 51877193959 is the proof (step 3 red,
env_reads skipped, nothing saying so).

**THE RULE, and it is the only one here.** A skip is ACCEPTABLE when the step before it is what prepares the thing the
check measures - a checkout, a build, an APK download, a mutation, a cache the check reads. It is NOT ACCEPTABLE when the
step before it is itself a check: then the two measure independent things and one hides the other.

Counted 2026-12-26 over all 24 workflows: **51 steps with a checker and no `if: always()`** - 22 not acceptable, 29
acceptable. Re-run the count before adding a step; if a new one lands in the first table, it is a finding, not a habit.

## Not acceptable - a check behind another check (22)

| workflow | job | step | sits behind |
| --- | --- | --- | --- |
| qa-full-gate.yml | gate-entry | Every script in this gate has a recorded passing run | checkout (the step itself, moved first) |
| qa-full-gate.yml | gate-entry | Every helper a QA script calls is defined in it or in its closure | Every script in this gate has a recorded passing run |
| qa-full-gate.yml | gate-entry | The aggregate pins every job this gate runs | the helper-closure check |
| qa-full-gate.yml | gate-entry | Every palette query a script types lands on the command it drives | the aggregate-pins check |
| qa-full-gate.yml | gate-entry | The mutation redcheck still names the rows the scripts carry | the palette-query check |
| qa-full-gate.yml | gate-entry | The generated index matches the scripts it indexes | the mutation-redcheck check |
| qa-gate.yml | docs | Every row a script declares is in ROW_INDEX.md | Every row id in the matrix is declared by a script |
| qa-gate.yml | docs | Every sourced path resolves to a file | the ROW_INDEX check |
| qa-gate.yml | docs | Every gate entry cites a commit main holds | the sourced-path check |
| qa-gate.yml | docs | No row counts lines of a dump and calls them nodes | the entry-cites-a-commit check |
| qa-gate.yml | docs | Pane-scope lint, and the F16 anchor rows' own self-test | the no-row-counts-lines check |
| qa-split.yml | split | Gate measured something: no declared row may be NO-SIGNAL | Row population |
| qa-split.yml | split | Control leg: every declared row says NO-SIGNAL | Gate measured something |
| qa-split.yml | merge | Row population | Union shard rows and assert full coverage |
| qa-split.yml | merge | Gate measured something | Row population |
| qa-split.yml | merge | Control leg | Gate measured something |
| qa-multi.yml | prep | Every row helper a call site runs is the body the fingerprint names | Every helper a QA script calls is defined |
| qa-multi.yml | merge | Every script wrote the rows the index declares | Union rows |
| qa-control-builds.yml | prepare | dump helper self-test | the prepare step above it |
| qa-control-builds.yml | prepare | git-command row predicate self-test | dump helper self-test |
| qa-ledger.yml | guard | Manual guard against the ledger | The workflow lint |
| qa-host.yml | host | Host checks | Host check runner self-test |
| qa-full-gate.yml | aggregate | Aggregate (expected job list is pinned) | Evidence tokens |
| qa-full-gate.yml | apk-static | Conversions have a test | APK static checks, no device |

## Acceptable - the step before it prepares what it measures (29)

The checkout step is unnamed in these workflows and is the step before most of them; a failure there stops the job
before anything can be measured, which is not a hidden skip.

| workflow | job | step | sits behind |
| --- | --- | --- | --- |
| qa-full-gate.yml | host-checks | The host suite | checkout |
| qa-full-gate.yml | env-reads | Every check can read the environment it needs | checkout (own job since 2026-12-26) |
| qa-full-gate.yml | self-tests-can-fail | Every self-test can be made to fail | checkout |
| qa-full-gate.yml | one-candidate-or-refusal | A reader that picks one file refuses | checkout |
| qa-full-gate.yml | gate-entry-post | Every entry is fresh, or re-certified by this run | checkout |
| qa-full-gate.yml | aggregate | Evidence tokens | checkout |
| qa-full-gate.yml | build-guard | The APK build is the commit this gate runs | Read the build run's commit |
| qa-full-gate.yml | apk-static | APK static checks, no device | Get debug APK from the build run |
| qa-fold.yml | build-guard | The APK build is the commit this run is about | Read the build run's commit |
| qa-matrix.yml | build-guard | The APK build is the commit this run is about | Read the build run's commit |
| qa-multi.yml | build-guard | The APK build is the commit this run is about | Read the build run's commit |
| qa-split.yml | build-guard | The APK build is the commit this run is about | Read the build run's commit |
| qa-split.yml | split | Row population | Run split rows on pinned APK |
| qa-gate-entry.yml | entry | The entries | The entry cache the pre check reads (the check's own input) |
| qa-host.yml | host | Host check runner self-test | checkout |
| qa-ledger.yml | collect | Say on the branch that the collection started | Check out the ledger branch |
| qa-ledger.yml | collect | Collect every completed run's rows | Say on the branch that the collection started |
| qa-ledger.yml | guard | The workflow lint | checkout |
| qa-ledger.yml | heartbeat-end | Write the run's conclusion on the branch | checkout (the job carries `if: always()`) |
| qa-control-builds.yml | prepare | the prepare step itself | checkout |
| qa-control-builds.yml | unit-leg | The named test, without the mutation and then under it | Check out the requested tree |
| qa-control-builds.yml | control | Record the provenance of this build | Apply the mutation |
| build.yml | build | The diff view is in the shipped APK | Stage APKs |
| identity-on-push.yml | identity | Every commit this push carried is authored and committed as | checkout |
| qa-gate.yml | docs | Every row id in the matrix is declared by a script | checkout |
| qa-full-gate.yml | gate-entry | Every check can read the environment it needs (moved out) | - |

**READ BEFORE TRUSTING THE SECOND TABLE.** Four were classified from their neighbours and read on 2026-12-26:
`qa-control-builds`/prepare (the step above the two self-tests is preparation, not a check), `qa-ledger`/heartbeat-end
(the job carries `if: always()`, so the step cannot be skipped by a sibling), `qa-gate-entry`/entry (the cache is the
check's own input, and a check cannot measure without it) and `build.yml`/diff view (the APKs are staged first). If one
of them changes shape, re-read it rather than moving it.
