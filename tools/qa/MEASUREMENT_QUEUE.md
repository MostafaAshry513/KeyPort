# The measurement lane's order, owned by the tree

WHY THIS FILE. The daily order used to live in the recurring prompt, and by 2026-12-23 three of its five items
had been landed for days - two runs were spent reading it to discover that. A backlog written into a prompt is a
second source of truth with no check on it. This file is the order, and `measurement_queue_check.py` proves every
line of it against the tree: a `[x]` whose evidence has gone reds, and a `[ ]` whose evidence has arrived reds too.
So the list cannot say "owed" about work that landed, and cannot say "done" about work that did not.

HOW TO READ IT. One item per line: `- [x| ] <id> <what it is> | evidence: <a grep the tree must satisfy>`.
`[x]` means the evidence must be FOUND; `[ ]` means it must be ABSENT. Nothing else in the file is read.

## The order

- [x] 1 cell_form check exists | evidence: tools/qa/cell_form_check.py
- [x] 2 row_population_check reads a wrapper's own forwarding position | evidence: The position this argument forwards, when it is a bare positional parameter
- [x] 3A the three GAP rows collapse to one computed ok each | evidence: resg GAP-FS-PORT-NOTERM "portrait, no terminal showing (header nodes $GH0, expect 0), drawer open (root row $PROJ nodes $GC0, expect 1): its top $GT0 is above where the terminal header ends ($HB), so the drawer is not pushed down when no terminal shows ($GDOK, expect 1). Same numbers on the ship and the fix"
- [x] 3B PERSIST-KILL-KIND reads its record back out of paths.txt | evidence: KK_RB=$(sed -n 's/^kill_kind=//p'
- [x] 3D BRACKET-JUMP-CHANNEL computes its own verdict | evidence: CH_OK=$([ "${CH:-0}" -ge 1 ] && echo 1 || echo 0)
- [ ] 3C COLD-TYPE-NOWAIT stays MANUAL with its reason written into the row | evidence: COLD-TYPE-NOWAIT is MANUAL because
- [ ] 4 the soft-keyboard rows, one a day | evidence: SOFTKEYS-ROW-1
- [ ] 5 the adb drop recovery time is measured, not guessed | evidence: ADB-DROP-RECOVERY

## Standing rules for this lane

- A row that reads a file or a screen must match the way the source publishes. Three instruments on 2026-12-22
  reported a product absence and were wrong the same way: a `wait_log` that returned "not found" in the same
  second it started, a tab guard that sampled once, and an F16 control whose exact grep missed a node carrying
  the whole buffer. When a presence check gets more precise, check that it cannot now miss what it used to catch.
- A row that cannot reach its subject says so by name. It never reports the subject's absence.
- A check that cannot fail is not a check, and a check placed after an `exit 0` is not running.
