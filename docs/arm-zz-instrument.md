# The measuring device: ZzComposeProbeTest

Disposable arm documentation. This page exists so that anyone who finds one of the probe runs later can tell which
class in it was the measuring device and which classes were the population under test.

## The instrument

`app/src/test/kotlin/app/keyport/ide/ZzComposeProbeTest.kt`, one method, `composingOneTextIdles`:

- a bare `createAndroidComposeRule<ComponentActivity>()`,
- `setContent { BasicText("one") }`,
- `waitForIdle()`,
- and a `println("KPPROBE[...]")` after it.

Same body as the six ZProbes (the Z1-Z6 series that idled at 6-13ms from position 6 to 61 in the adjacency run), and
the only annotation on it is `@Config(sdk = [34])`. It composes nothing from the app. It is not a regression test and
it is not evidence about any product code.

## Its 60-second timeout is the reading, not the run's red

- Green probe: idles in 0.059s-0.197s of class time, 6-17ms of self-reported idle. That is the "no poison" reading.
- Red probe: `androidx.test.espresso.AppNotIdleException: Compose did not get idle after N attempts in 60 SECONDS.
  Please check your measure/layout lambdas, they may be causing an infinite composition loop. Or set Espresso's master
  idling policy if you require a longer timeout. The following Idle Conditions failed .` at 60.02-60.03s.

The shared signature with the real subject (S7Test, S8Test, S9Test) is the exception shape: `AppNotIdleException` with
an EMPTY Idle Conditions list. That is what licenses the probe as a stand-in for those classes. Nothing about content
does.

The attempt count is NOT a fingerprint. The same believed mechanism produced 4,074,451 attempts (N=56), 2,913,645
(N=57), 10,651,128 (halfA) and 5,568,237 (pair), all at a 60.02-60.03s timeout - a 3.7x spread. It measures how fast
the idle loop spins in that JVM, not what it waits for.

The probe's own stdout does not survive a hang: `system-out` is empty CDATA in every red arm, so the probe cannot say
whether it hung inside `waitForIdle` or before `setContent`. Do not read its silence as either.

## Arms that used it

Every run below is a filtered arm on its own branch, with its own empty `EXPECTED` and an arm-status proof of life, so
the census goes red on any failure and never says which class. The failing class has to be read from the artifact.

| arm | run | population | probe |
|---|---|---|---|
| N=56 | 47673127677 | 57 classes | FAIL 60.026s, 4,074,451 attempts |
| N=57 | 47673132750 | 58 classes | FAIL 60.028s, 2,913,645 attempts |
| S11Test + Zz | 47675978247 | 2 classes | idle 17ms |
| halfA 1-26 + S11 + Zz | 47676386298 | 28 classes | FAIL 60.029s, 10,651,128 attempts |
| halfB 27-53 + S11 + Zz | 47676399737 | 29 classes | idle 14ms |
| A1 1-13 + S11 + Zz | 47677897653 | 15 classes | idle 8ms |
| A2 14-26 + S11 + Zz | 47677907095 | 15 classes | idle 19ms |
| pair CS + DFE + S11 + Zz | 47678423304 | 4 classes | FAIL 60.031s, 5,568,237 attempts |
| ablation A CS + S11 + Zz | 47679874368 | 3 classes | pass 0.064s |
| ablation B DFE + S11 + Zz | 47679883649 | 3 classes | pass 0.197s |
| ablation C CS + DFE + Zz | 47679893561 | 3 classes | pass 0.059s |

A red probe is a reading about the JVM it ran in. It is not a product defect and no expected-red list may carry it.
