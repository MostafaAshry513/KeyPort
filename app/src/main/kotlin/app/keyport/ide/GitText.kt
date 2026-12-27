package app.keyport.ide

/**
 * The path of a server file relative to the server folder git runs in, or null when it is not inside it.
 *
 * The same prefix rule as DocPath.relative, applied to the remote path the tab carries: only a path under [root]
 * with a separator boundary counts, a sibling whose name merely starts with the root does not, and the root itself
 * is not a file. A trailing slash on [root] is the same root.
 */
fun repoRelativePath(root: String, file: String): String? {
    val base = root.trimEnd('/')
    if (base.isEmpty() || file == base || !file.startsWith("$base/")) return null
    return file.removePrefix("$base/").takeIf { it.isNotEmpty() }
}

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
 * A two-step arm: the key that was warned about, and the fingerprint of the state the warning described.
 *
 * The first user was the branch delete, where the key is a branch and the fingerprint is the commits `-D` would leave
 * unreachable; the second is the stash drop, where the key is a stash ref and the fingerprint is the entry itself. Both
 * are the same rule, which is why this is not a branch class any more: the second press means "yes, act on exactly what
 * you just described", and an arm that outlives a change in that state - a branch that grew a commit, a stash list that
 * moved - is an arm authorising something the user was never shown. Revert.stillArmed applies the same rule to a buffer.
 */
internal class Arm {
    private var key: String? = null
    private var print: List<String> = emptyList()

    fun arm(k: String, fingerprint: List<String>) { key = k; print = fingerprint }

    fun holds(k: String, fingerprint: List<String>): Boolean = key == k && print == fingerprint

    fun clear() { key = null; print = emptyList() }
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
