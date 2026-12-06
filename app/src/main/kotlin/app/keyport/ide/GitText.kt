package app.keyport.ide

/**
 * The command that asks git for the repository root, and the reader for its answer.
 *
 * These two are one unit and are tested together: git prints its warnings on stderr ("unable to access
 * .../.config/git/ignore", "LF will be replaced by CRLF"), and a session that folds stderr into stdout puts that
 * warning in front of the toplevel. The reader then has no path to give, and the app told the user it was not in a
 * git repository while standing in one.
 */
internal fun toplevelCommand(dir: String): String =
    "git -C " + "'" + dir.replace("'", "'\\''") + "'" + " rev-parse --show-toplevel 2>&1"

/** The repository root [raw] reports, or null when it reports none. */
internal fun repoRootOf(raw: String): String? = raw.trim().takeIf { it.startsWith("/") }

/**
 * What the pane's footer says after an apply: the verb in the past tense when the command said nothing, git's own
 * first line when it had something to say. Extracted so the word a person reads can be asserted directly, instead of
 * being reachable only through a composed frame.
 */
internal fun applyResultMessage(verb: String, out: String): String {
    val first = out.lineSequence().firstOrNull { it.isNotBlank() }?.trim()?.take(80) ?: ""
    return if (first.isEmpty()) "${verb}d" else first
}
