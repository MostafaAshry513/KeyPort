#!/usr/bin/env bash
# R11a MAP CONTROL rows: the same rows as r11a_hunk_rows.sh, run against a build whose hunk map is stubbed back to
# "the first hunk" (tools/qa/mutations/hunk-index-first.patch) - the bug R11a removed. There the rows that read a
# SECOND block must come back RED, while the rows that read the first block still pass, which is exactly why the
# first-block rows are route evidence and not map evidence.
# Dispatch this script with the mutated build's run id, r11a_hunk_rows.sh with the feature build's run id, and
# r11a_hunk_control_rows.sh with the whole-file staging build's run id. Three builds, three runs, no shared run id:
# qa-multi.yml takes one build_run_id per dispatch, and a control that reuses the feature build's APK attests to a
# red that came from the feature (see the RECORD in r11a_hunk_rows.sh).
EXPECT=nohunkmap exec bash "$(dirname "$0")/r11a_hunk_rows.sh" "$@"
