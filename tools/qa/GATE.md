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

## Running it
    tools/qa/gate_walk.sh app-debug.apk gate-out      # walk + gap rows + full regression, fails on any FAIL
    GATE_SCRIPTS="bracket_rows.sh pty_rows.sh" tools/qa/gate_walk.sh app-debug.apk out   # narrower set, for a fix
A green gate means: zero FAIL rows, every walk frame present, and every prior row script green on that build.
