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
    "git -C " + "'" + dir.replace("'", "'\\''") + "'" + " rev-parse --show-toplevel 2>/dev/null; echo KPRC=$?"

/**
 * The repository root [raw] reports, or null when it reports none.
 *
 * stdout only, with the exit status on its own marker, because git writes its warnings to stderr: folded in, a
 * warning about an unreadable config file arrives in front of the path, the path stops looking like a path, and the
 * app told the user it was not in a git repository while standing in one. The marker also separates "git named a
 * root" from "git failed and printed nothing", which an empty string cannot.
 */
internal fun repoRootOf(raw: String): String? {
    val i = raw.lastIndexOf("KPRC=")
    if (i < 0) return null
    val code = raw.substring(i + 5).trim().takeWhile { it.isDigit() }
    if (code != "0") return null
    return raw.substring(0, i).trim().lineSequence().firstOrNull { it.isNotBlank() }?.trim()
        ?.takeIf { it.startsWith("/") }
}

/**
 * What the pane's footer says after an apply: the verb in the past tense when the command said nothing, git's own
 * first line when it had something to say. Extracted so the word a person reads can be asserted directly, instead of
 * being reachable only through a composed frame.
 */
internal fun applyResultMessage(verb: String, out: String): String {
    val first = out.lineSequence().firstOrNull { it.isNotBlank() }?.trim()?.take(80) ?: ""
    return if (first.isEmpty()) "${verb}d" else first
}

/**
 * Two-step confirmation for a destructive key in the diff pane.
 *
 * Discarding a hunk cannot be undone, and the pane's keys are single presses that a phone keyboard sends easily by
 * accident. The first press arms the block under the view and says so; only a second press on the same block does
 * it, and moving to another block disarms, so a stray key never destroys work it was not pointed at.
 */
/**
 * The arm a branch delete carries: which branch was warned about, and the commits the warning named.
 *
 * Deleting with `-D` cannot be undone from the app, and `git branch -d` refuses a branch whose commits are not merged -
 * which is the branch a user most often wants gone after a squash merge. So the first run warns and names the commits,
 * and the second one deletes. The arm holds only while the branch still carries exactly the commits the warning showed:
 * a branch that moved since the warning is not the branch the user agreed to delete, the same rule Revert.stillArmed
 * applies to a buffer that was edited after its warning.
 */
internal class BranchArm {
    private var name: String? = null
    private var commits: List<String> = emptyList()

    fun arm(branch: String, unmerged: List<String>) { name = branch; commits = unmerged }

    fun holds(branch: String, unmerged: List<String>): Boolean = name == branch && commits == unmerged

    fun clear() { name = null; commits = emptyList() }
}

internal class DiscardGate {
    private var armed: Int? = null

    /** True when this press should discard. */
    fun press(anchor: Int): Boolean {
        if (armed == anchor) { armed = null; return true }
        armed = anchor
        return false
    }

    /** What the footer says about the press that did not discard. */
    fun prompt(anchor: Int): String = if (armed == anchor) "D again discards this hunk" else ""

    fun disarm() { armed = null }
}
