# KeyPort warm Android dev machine

This is an opt-in GitHub Codespace configuration for a 4-core Linux Codespace with Android SDK 35 and an API 34 `google_apis` Pixel 6 emulator, matching the KeyPort CI test runner (`qa-*.yml`). Nothing starts until a maintainer creates a Codespace using this configuration. It requests `/dev/kvm`; the startup script fails closed if KVM is missing rather than silently using slow software emulation.

## Create, start, and stop

Use the repository's Codespaces menu and choose `tools/devmachine/.devcontainer/devcontainer.json` as the configuration. Choose the 4-core machine. Check the account's live Codespaces included-usage and storage figures first. Set a short idle timeout (10 minutes is a practical default) in Codespaces settings, and stop the machine explicitly at the end of a work session. For later sessions:

```sh
gh codespace list
gh codespace start -c CODESPACE_NAME
gh codespace ssh -c CODESPACE_NAME
# End every session, even if the terminal disconnects:
gh codespace stop -c CODESPACE_NAME
```

Do not run `gh codespace create` until account quota/storage have been checked and a user has chosen the start route. For the configuration in this folder, open Codespaces on the repository, choose this devcontainer file, select 4 cores, and use a short idle timeout (5–10 minutes). A Codespace is billed while active, not merely while connected. A stopped Codespace still consumes storage while it exists.

The personal GitHub Free allowance is currently 120 core-hours and 15 GB-month of storage. A 4-core machine consumes 4 core-hours per active hour, so 30 active hours exhaust 120 core-hours. It includes no slack for accidental overnight sessions. Storage accrues while the Codespace exists; deleting it reduces future storage accrual, not storage already counted in the current billing month. Check current account billing because plan and remaining quota can differ. GitHub's billing docs say use beyond included quota is blocked when there is no payment method; with a payment method, check budgets. Keep a $0 Codespaces spending budget if the owner wants a hard no-overage guard.

## First boot

The first creation downloads the Android command-line tools, API 35 platform/build tools, and API 34 Google APIs x86_64 system image, then creates the AVD. This setup can take several minutes and uses storage. `postStartCommand` starts the emulator in the background and waits for Android to finish booting, so disconnect/reconnect preserves a warm emulator while the Codespace remains active. If it was stopped, start it again with `bash tools/devmachine/boot-emulator.sh`.

## Edit, install, and run targeted rows

The project does not currently contain a Gradle wrapper. The devcontainer installs Gradle 8.9, Java 17, and Python 3.12, matching CI. Make an incremental build, install it, then invoke the assigned row script against the same connected emulator:

```sh
gradle :app:assembleDebug
adb install -r -t app/build/outputs/apk/debug/app-debug.apk
# Choose one targeted suite for the code changed:
bash tools/qa/fold_rows.sh app/build/outputs/apk/debug/app-debug.apk /tmp/fold-out
bash tools/qa/landscape_rows.sh app/build/outputs/apk/debug/app-debug.apk /tmp/landscape-out
bash tools/qa/r15a_rows.sh app/build/outputs/apk/debug/app-debug.apk /tmp/r15a-out
cat /tmp/fold-out/results.md
```

Each runner installs its APK itself, so use one row-suite command after building rather than doing a redundant manual install first. For an iterative edit→build→install cycle without the row script, use `gradle :app:installDebug`; it incrementally compiles and installs the app on the already-booted emulator. QA runs are stateful and reset app/device data as their scripts specify; use a clean worktree and inspect result files/screenshots before relying on a result. R15a runs `adb root`, matching CI's userdebug emulator behavior.

The runner scripts use one emulator. Do not run two suites concurrently. `landscape_rows.sh` changes device display orientation/size; rerun `boot-emulator.sh` only to restart a wedged emulator, not between ordinary suites. To stop only the emulator while keeping the Codespace open: `adb emu kill`. To stop the billable machine use `gh codespace stop`, not just closing the terminal.

## Usage discipline

- Start only for an active edit/test session, then explicitly stop it. The 10-minute idle timeout is a backstop, not a session manager.
- At 4 cores, 30 hours/month is the entire 120 core-hour free allocation. A 2-hour session costs 8 core-hours; eight 2-hour sessions use 64.
- Check the billing usage page before/after sessions, including storage. SDK/AVD downloads and Gradle caches make the custom setup several GB; remove the Codespace when it is no longer useful, after exporting any needed work.
- Do not add Codespaces prebuilds: they add Actions compute and storage without helping this single-user warm loop.
- The emulator process only stays warm while the Codespace is running. Auto-stop protects usage but requires the emulator to boot again next session.
