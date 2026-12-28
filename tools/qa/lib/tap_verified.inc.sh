# tap_verified.inc.sh - a tap that says whether the screen changed, so a row cannot blame the product for a tap that missed.
#
# WHY THIS EXISTS. On 28 Dec 2026 the f16 leg tapped f16c.md, the screen did not change, tapt returned 0 and the row wrote
# "did not open as a markdown buffer" - a product verdict about something that happened in the tool. The device box measured it:
# ed.xml and tree.xml carried the same md5 at two different times. That is a third shape of the same family as the rows that do
# not read tapt's state: here tapt returned success, the node existed, the tap happened, and the screen stayed the same - so
# reading tapt's state cannot catch it. Only a screen-changed check can, and it belongs here so the next leg does not repeat it.
#
# CONTRACT
#   tapt DUMPNAME ERE
#     0  the screen changed after the tap
#     1  the tap landed and the screen did NOT change - TAPT_UNCHANGED_WHY names both dumps and their md5
#     2  the tap was not made - TAPT_WHY says which step failed (the dump before, the node lookup, the dump after)
#   The dumps are $OUT/<DUMPNAME>.xml and $OUT/<DUMPNAME>-after.xml, so each call keeps its own evidence instead of erasing a
#   shared file (ed.xml was one path for every row of the leg).
tapt() { # dumpname ERE
  local name=$1 pat=$2 before after xy
  TAPT_WHY=""; TAPT_UNCHANGED_WHY=""
  dump "$name" >/dev/null 2>&1 || { TAPT_WHY="the dump before the tap failed ($name.xml)"; return 2; }
  before=$(md5sum "$OUT/$name.xml" 2>/dev/null | awk '{print $1}')
  xy=$(tap_text "$name" "$pat") || { TAPT_WHY="no node matches $pat in $name.xml"; return 2; }
  adb shell input tap $xy
  sleep 1.5
  dump "$name-after" >/dev/null 2>&1 || { TAPT_WHY="the dump after the tap failed ($name-after.xml)"; return 2; }
  after=$(md5sum "$OUT/$name-after.xml" 2>/dev/null | awk '{print $1}')
  [ -n "$before" ] && [ "$before" != "$after" ] && return 0
  TAPT_UNCHANGED_WHY="the tap on $pat did not change the screen ($name.xml and $name-after.xml are both md5 ${before:-none})"
  return 1
}
