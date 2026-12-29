package app.keyport.ide

/**
 * The server's text search, with grep's own exit status kept.
 *
 * `grep -rIn ... 2>/dev/null | head -80` answers three different things with the same empty string: no match, a grep that
 * refused (an unreadable directory, a missing folder, a pattern the server's grep cannot compile), and a session that
 * dropped. The palette printed "No results" for all three, so a search that never ran read as a search that found nothing.
 *
 * grep's exit status is the difference, and it is 1 for "no lines selected" and 2 for "something went wrong" - which is
 * why this cannot be a truthiness check: exit 1 is an answer and exit 2 is a refusal, and treating them alike is the same
 * defect one layer down. The status travels back on a marker because [RemoteFs.exec] keeps stdout only.
 *
 * The cap and the unparsed lines are said out loud for the same reason: 80 matches is a truncated answer, and a line that
 * is not `path:line:text` is grep's own words rather than a hit - the git panel already names those ("git printed N
 * line(s) that are not file entries") and the search panel did not.
 */
object RemoteGrep {
    /** How many matches the palette shows. Beyond this the answer is truncated, and the truncation is said. */
    const val CAP = 80

    /** One hit: the file, the line number, and the line's text. */
    data class Hit(val path: String, val line: Int, val text: String)

    data class Listing(val hits: List<Hit>, val refusal: String, val note: String, val skipped: List<String>) {
        val ok: Boolean get() = refusal.isEmpty()
    }

    /** The command line; [dirQuoted] and [patternQuoted] are already shell-quoted by the caller. */
    fun command(dirQuoted: String, patternQuoted: String, mode: String, caseSensitive: Boolean): String {
        val ignore = if (caseSensitive) "" else "-i "
        return "out=\$(grep -rIn $mode $ignore--exclude-dir=.git --exclude-dir=node_modules --exclude-dir=__pycache__ " +
            "-m 5 -- $patternQuoted $dirQuoted 2>/dev/null); rc=\$?; printf '%s\\n' \"\$out\" | head $CAP; echo KPRC=\$rc"
    }

    private val LINE = Regex("^(.*?):(\\d+):(.*)$")

    fun parse(out: String): Listing {
        val all = out.lines()
        val markerAt = all.indexOfLast { it.trimStart().startsWith("KPRC=") }
        val status = if (markerAt < 0) null else all[markerAt].trim().removePrefix("KPRC=").trim().toIntOrNull()
        val body = (if (markerAt < 0) all else all.subList(0, markerAt)).filter { it.isNotBlank() }
        // grep's own answer: 2 or more is a refusal. 1 is "no lines selected", which is a result and not a failure.
        if (status != null && status >= 2) {
            return Listing(emptyList(), "grep exited $status on the server: the search could not run", "", emptyList())
        }
        // A MARKER THAT NEVER CAME, WITH NOTHING BESIDE IT, IS THE THIRD ANSWER AND IT WAS STILL PRINTING THE FIRST.
        // The command prints KPRC= after the hits, so the marker is absent only when the server did not answer at all -
        // the session dropped, the exec returned nothing, or the command never started. That is exactly the case this
        // object exists for ("a search that never ran read as a search that found nothing") and it was one branch short:
        // an empty body with no status fell through to hits=empty, which the palette prints as "No results". Hits with no
        // marker stay an answer - an older server, RemoteGrepTest.noStatusIsNotARefusal - so only the empty case refuses.
        if (status == null && body.isEmpty()) {
            return Listing(emptyList(),
                "the server did not answer, so the search did not run (no status line and no output from grep)", "", emptyList())
        }
        val hits = ArrayList<Hit>()
        val skipped = ArrayList<String>()
        for (l in body) {
            val m = LINE.find(l)
            val ln = m?.groupValues?.get(2)?.toIntOrNull()
            if (m == null || ln == null) skipped.add(l.trim()) else hits.add(Hit(m.groupValues[1], ln, m.groupValues[3]))
        }
        val capped = hits.size >= CAP
        val note = when {
            capped -> "only the first $CAP matches are listed"
            skipped.isNotEmpty() -> "${skipped.size} line(s) from grep were not matches: ${skipped.first().take(60)}"
            else -> ""
        }
        return Listing(if (capped) hits.take(CAP) else hits, "", note, skipped)
    }
}
