# R12 Kotlin device check

Base: main b313389. No app or workflow changes. `r12_rows.sh` gains only an early return after its helper definitions, enabled by `R12_HELPERS_ONLY=1`; normal TS/Go runs are unchanged.

Mechanical runner: apply this commit on branch `kp-lsp-kotlin`, then dispatch **KeyPort split QA** on that branch, `script=r12_kotlin_rows.sh`, `rows=` empty, `shards=1`, `api_level=34`, pinned `build_run_id` for main b313389 (or a later build with the same RemoteLsp/MainActivity code). This is a row-only patch, so a new APK is not required. No standalone workflow dispatch by the developer.

Uses the workflow's throwaway SSH user qa, not a user's host. Downloads fwcd/kotlin-language-server 1.3.13/server.zip with a checked SHA256. Java must be installed on the runner, as it is in the existing Ubuntu Android workflow. No Gradle project download: a settings.gradle.kts root marker, a cross-file function and a planted String-to-Int mismatch. Missing Kotlin stdlib can produce extra diagnostics; those cannot satisfy the strict line-2 Type mismatch check.

Runs **absent-before**, **live**, **absent-after**, in that order. Each arm force-stops and pm-clears the app (tabs, session and diagnostics), rewrites identical fixtures, generates/authorizes a new SSH key, opens an SSH shell, and opens KpR12Main.kt through SFTP. Each arm checks source-tab-present and target-tab-absent before F12. SSH or fixture failure exits as setup failure, never as a valid negative. A real Kotlin binary is moved out of PATH in absent arms. Any existing Kotlin process is killed between arms. No fake protocol responder.

The same F12 and Problems assertions run in all arms, unconditionally. Raw feature rows stay **FAIL** in the absent arms:

- `No definition returned: target tab absent or wrong line`
- `No Kotlin diagnostic returned: line-2 type mismatch absent`

The wrapper checks those exact failure reasons, zero launches for absent arms, and both PASS plus at least one server launch in live. An unexpected PASS in either absent arm is a control failure, not a success. The post-live absent arm guards against stale data. Crashes, absent prerequisites, a failed shell or missing source fixture invalidate the control. A bounded polling window is used to observe the feature result, not a timeout/connection-refused exception as proof. Missing-binary observations are saved separately, never used as either feature assertion.

Artifacts in each arm: results.md, screenshots and XML for definition/Problems, server-state.txt with PATH/process/launch evidence, Kotlin stderr and wrapper launches, full logcat, fixture copies, pm-clear result. The top results.md keeps every raw row, including the expected FAILs. control-verdict.txt distinguishes EXPECTED RED from CONTROL FAILURE; the script exits nonzero on invalid controls or a live feature failure. A green workflow means a valid red/green/red experiment, not nine green feature rows. Inspect screenshots before calling the device result ready.

Local checks before device dispatch:

```
bash -n tools/qa/r12_rows.sh tools/qa/r12_kotlin_rows.sh
python3 tools/qa/r12_kotlin_assert_test.py -v
```

11 checker tests cover wrong-line/unrelated diagnostics, source text, expected reds, stale green, wrong-layer setup, crash, accidental server launch and live-without-launch. These are checker tests only, not device evidence.

Desktop preflight against the real pinned Kotlin server: cross-file definition at source line 3 character 18 returns KpR12Target.kt line 1, and the planted line-2 Type mismatch is published. Device SSH/UI leg remains unproven until the runner returns its artifacts. No ROADMAP verification claim is changed by this patch.
