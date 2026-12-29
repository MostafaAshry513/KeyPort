# palette.inc.sh - does this build carry the palette command a row is about to press?
#
# WHY THIS EXISTS. Three rows in symbol_rows.sh pressed palette commands that no build has: "Edit: Copy the Selection as a
# Code Block", "Go: Copy the Outline", and - found by the same reading - "Go: Next Symbol" and "Go: Previous Symbol". Four
# more sit in landing_rows.sh. A row that presses a command this build does not carry writes a verdict about a product it
# never entered, and the palette's own screen says so in one line: a query that matches nothing lists no rows.
#
# WHAT IT READS. The app writes `palette <where> mode=<mode> index=<i> of <n>` on every change, so the LAST such line
# after the query is typed is this query's list, and n=0 means no command whose label matches the query. Nothing is added
# to the app for this.
#
# IT ASKS BEFORE ANYTHING PRESSES ENTER, so a missing command never runs some other command by accident, and the caller
# writes an abstention naming the query and this line instead of a FAIL about the feature.
#
# THE CALLER NEEDS: $OUT/logcat-full.txt, a shot() and the ctrl/shift/txt/key helpers, which every row script already has.
# PAL_LAST carries the line it read, for the caller's evidence cell.
#
# THREE ANSWERS, NOT TWO, and the caller must keep them apart: a count, an empty string when no line was written, and 0.
# "the palette listed 0 rows" is a fact about the build; "no line was written" is a fact about the read, and a row that
# reported the second as the first would be blaming the product for a log it never got. So every caller tests -z first,
# then 0, and only the 0 branch may say the command is missing.

palrows() { # QUERY TAG -> the number of palette rows for QUERY on stdout; sets PAL_LAST to the app's own line
  local q=$1 tag=$2 mark line
  mark=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  cshift p; sleep 1; txt "$q"; sleep 1; shot "$tag"
  line=$(tail -n +$((mark + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'palette [a-z]* mode=[A-Za-z]* index=[0-9-]* of [0-9]*' | tail -1)
  PAL_LAST=$line
  printf '%s' "$line" | sed -n 's/.* of \([0-9]*\)$/\1/p'
}
