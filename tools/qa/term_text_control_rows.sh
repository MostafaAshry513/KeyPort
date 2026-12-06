#!/usr/bin/env bash
# TERMINAL-TEXT CONTROL rows: the same rows as term_text_rows.sh, run against a build whose accessibility node is gone
# (tools/qa/mutations/terminal-text-off.patch) - the state the pane was in before this change, when uiautomator saw an
# empty View where the terminal is. There the six text rows (TXT0..TXT5) must come back RED while the two route rows
# (TXT-OPEN, TXT-ROUTE) still pass, which is what makes a red text row evidence about the node rather than about a
# terminal that never opened.
#
# Dispatch this script with the mutated build's run id and term_text_rows.sh with the feature build's run id. Two
# builds, two runs, no shared run id: qa-multi.yml takes one build_run_id per dispatch, and a control that reuses the
# feature build's APK attests to a red that came from the feature.
EXPECT=notext exec bash "$(dirname "$0")/term_text_rows.sh" "$@"
