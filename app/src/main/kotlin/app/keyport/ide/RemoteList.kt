package app.keyport.ide

/**
 * The server's file listing for quick open, with the status that [RemoteFs.exec] throws away.
 *
 * `exec` keeps stdout, drops stderr and returns no exit status, so `find ... 2>/dev/null | head -8000` answered a failed
 * find and an empty folder with the same thing: nothing. The palette then printed "0 files under /x" over a folder it had
 * not read - the defect this tree keeps finding, a read that did not happen presented as a read that found nothing.
 *
 * So the command carries its own status back on a marker (the same shape GitRemote uses for `KPRC=`), and the parse says
 * which of the three answers it is: a listing, a refusal with the status, or a listing that stopped at the cap. Nothing
 * here invents a failure: a marker that is missing is "no status", not "failed".
 */
object RemoteList {
    /** How many paths quick open takes. Beyond this the list is truncated, and the truncation is said out loud. */
    const val CAP = 8000

    /** The command line; [dirQuoted] is the folder, already shell-quoted by the caller. */
    fun command(dirQuoted: String): String =
        "out=\$(find $dirQuoted -type f -not -path '*/.git/*' -not -path '*/node_modules/*' -not -path '*/__pycache__/*' 2>/dev/null); " +
            "rc=\$?; printf '%s\\n' \"\$out\" | head $CAP; echo KPRC=\$rc"

    /** What came back: the paths, a refusal (empty when there is none), and a note about the cap (empty when not hit). */
    data class Listing(val files: List<String>, val refusal: String, val note: String) {
        val ok: Boolean get() = refusal.isEmpty()
    }

    fun parse(out: String): Listing {
        val all = out.lines()
        val markerAt = all.indexOfLast { it.trimStart().startsWith("KPRC=") }
        val status = if (markerAt < 0) null else all[markerAt].trim().removePrefix("KPRC=").trim().toIntOrNull()
        val body = (if (markerAt < 0) all else all.subList(0, markerAt)).map { it.trim() }.filter { it.isNotEmpty() }
        if (status != null && status != 0) {
            return Listing(emptyList(), "find exited $status on the server: the folder could not be read", "")
        }
        val capped = body.size >= CAP
        return Listing(if (capped) body.take(CAP) else body, "", if (capped) "only the first $CAP files are listed" else "")
    }
}
