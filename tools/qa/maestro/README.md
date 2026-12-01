# KeyPort human-flow QA with Maestro

Maestro (github.com/mobile-dev-inc/maestro, maestro.dev) is a black-box UI driver that talks
to the app the way a person does: it finds things by the text on screen, taps them, drags,
long-presses, types, rotates and takes screenshots. Flows are plain YAML, so each flow reads
like a user story and can be reviewed without knowing the app's internals.

## Why Maestro here

The bugs the user hit on s4 were basic phone behaviour: tapping the terminal did not give it
focus again, dragging did not scroll, tabs and palette rows were not tappable, the terminal was
not a real shell. Those are touch and gesture behaviours. The older scripts drive the device
with `adb shell input tap <x> <y>` and `input keycombination`, which is fine for keyboard work
but blind to what a finger does on glass.

## How the two halves split

| Half | Tool | What it does |
| --- | --- | --- |
| Finger | Maestro | taps by visible text, drags with a duration, long presses, types, rotates, screenshots, asserts text is visible |
| Keyboard and probes | adb | keyboard shortcuts, the SAF folder picker, `dumpsys input_method` focus checks, `uiautomator dump` text assertions, logcat crash detection |

`run_maestro.sh` is the driver: it installs the APK, stages test files, prepares each state with
adb, runs one Maestro flow per behaviour, then asserts the result from the device (a file the
typed command wrote, a status-bar column, an IME target, a screenshot diff). A row is PASS only
when the assertion holds; rows a human must judge are MANUAL and never count as verified.

## Run it

Locally (emulator or phone attached):

```
bash tools/qa/maestro/run_maestro.sh app/build/outputs/apk/debug/app-debug.apk maestro-out
```

On GitHub Actions, pinned to a successful build run:

```
gh workflow run qa-maestro.yml -f build_run_id=<run id>
```

Artifacts: `maestro-out/results.md`, `maestro-out/shots/<flow>/` (screenshots),
`maestro-out/junit/*.xml`, `maestro-out/logcat-full.txt`, `maestro-out/<flow>.log`.

## Flows

| Flow | Behaviour |
| --- | --- |
| 01_first_launch | welcome text, tap the editor, type, status bar moves to Col 6 |
| 02_terminal_tap_focus | tap the terminal body, type a command that writes a file |
| 03_editor_refocus | tap the editor to take focus back from the terminal |
| 04_terminal_scroll | drag up and down inside the terminal history |
| 05_editor_scroll | drag inside a 300-line document |
| 06_tabs_touch | tap the first tab and check its text comes back |
| 07_palette_touch | filter the palette by typing and tap the row |
| 08_tree_touch | tap a file row in the sidebar tree |
| 09_rotate | landscape and back with the text intact |
| 10_arabic_typing | type Arabic into the editor |
| 11_real_shell | arithmetic, `ls /`, `bash --version` in the local terminal |

The soft-keyboard/IME gate needs a phone-like AVD (`hw.keyboard=no`) and lives in
`qa-gate.yml` with `tools/qa/qa_touch.sh`. The Maestro workflow runs with a hardware keyboard
profile on purpose, so the soft IME does not cover the tap targets.
