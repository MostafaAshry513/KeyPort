#!/usr/bin/env bash
# Job-control verdicts for the local shell, pure, so tools/qa/term_jobs_selftest.sh can run them with no emulator.
#
# WHAT IS BEING MEASURED, and why it is a question at all. Job control needs the shell to have a CONTROLLING terminal:
# ash only enables monitor mode when its stdin is a tty it controls, and `jobs`, `fg`, `bg` and Ctrl+Z all follow from
# that. The pty is created by the termux terminal JNI: the child closes the master, calls setsid(), and only then opens
# the slave (termux.c, the createSubprocess child branch) - on Linux an open of a terminal by a session leader with no
# controlling terminal makes that terminal its controlling terminal, so the shell should have one. "Should" is the
# reason these rows exist: a library upgrade, a different pty, or a shell started with stdin redirected would each
# take job control away and nothing else in the tree would notice.
#
# The rows read the pane's own accessibility node, so the verdict is the text the user sees, not a screenshot.
tj_has() { # text fixed-string -> 1 when the text contains it
  printf '%s\n' "$1" | grep -qF -- "$2" && echo 1 || echo 0; }

tj_running_ok() { # text -> a numbered job is listed as Running, and it is the sleep this row started
  { [ "$(tj_has "$1" '[1]')" = 1 ] && [ "$(tj_has "$1" Running)" = 1 ] && [ "$(tj_has "$1" 'sleep 30')" = 1 ]; } && echo 1 || echo 0; }

tj_stopped_ok() { # text -> the same job is listed as Stopped after Ctrl+Z
  { [ "$(tj_has "$1" '[1]')" = 1 ] && [ "$(tj_has "$1" Stopped)" = 1 ] && [ "$(tj_has "$1" 'sleep 30')" = 1 ]; } && echo 1 || echo 0; }

tj_nojobcontrol_ok() { # text -> the shape a shell without a controlling terminal leaves: jobs is not a command
  { [ "$(tj_has "$1" 'jobs: not found')" = 1 ] || [ "$(tj_has "$1" 'no job control')" = 1 ]; } && echo 1 || echo 0; }
