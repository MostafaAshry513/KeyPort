#!/usr/bin/env bash
# R11a CONTROL rows: the same rows as r11a_hunk_rows.sh, run against the control build (branch kp-r11a-control)
# where stageHunks stages the whole file - the bug R11a removes. There the feature rows must come back RED and the
# R11A-CTL rows are the ones that must pass, which is what makes the feature rows mean something on the fix build.
# Dispatch this script with the control build's run id, and r11a_hunk_rows.sh with the feature build's run id.
EXPECT=stub exec bash "$(dirname "$0")/r11a_hunk_rows.sh" "$@"
