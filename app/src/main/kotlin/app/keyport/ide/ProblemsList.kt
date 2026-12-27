package app.keyport.ide

/**
 * One line of the problems list.
 *
 * THE LIST NOW HAS SEVERAL PRODUCERS - pyflakes, the bracket check, and the YAML, TOML, Markdown, Dockerfile and XML checks this lane
 * added - and a row that does not say which one spoke leaves a reader unable to tell "my YAML is wrong" from "the app misread my YAML",
 * which are the two things worth knowing before editing anything. The producer is appended only when there is one: a diagnostic from a
 * checker that does not name itself reads exactly as it did.
 *
 * The message is capped, because a row is one line on a phone and a long message would push the position out of sight.
 */
object ProblemsList {
    const val MESSAGE_MAX = 80

    /**
     * The order the list is shown in: errors before warnings, then document order.
     *
     * A PHONE SHOWS ABOUT SIX ROWS, so an ordering that follows whatever the checker happened to emit means an error can sit below the
     * fold while a warning is on the first screen - which reads as "no errors" to the person scrolling it. Severity is the first key for
     * that reason, and line/column after it so two errors of the same file read top to bottom.
     */
    /**
     * What the problems palette says beside its header: "2 errors, 5 warnings" - or one of them, or nothing.
     *
     * THE COUNT IS THE ONLY THING VISIBLE BEFORE SCROLLING. A phone shows about six rows, so "is anything wrong, and how badly" has to be
     * answerable from the header word alone; the rows then say which. Zero problems says "none", because a blank header reads as a list
     * that failed to load.
     */
    fun header(diags: List<Diag>): String {
        val e = diags.count { it.severity == 1 }
        val w = diags.size - e
        fun n(k: Int, one: String, many: String) = "$k " + (if (k == 1) one else many)
        return when {
            diags.isEmpty() -> "problems: none"
            e > 0 && w > 0 -> "problems: ${n(e, "error", "errors")}, ${n(w, "warning", "warnings")}"
            e > 0 -> "problems: ${n(e, "error", "errors")}"
            else -> "problems: ${n(w, "warning", "warnings")}"
        }
    }

    fun order(diags: List<Diag>): List<Diag> =
        diags.sortedWith(compareBy<Diag> { it.severity }.thenBy { it.line }.thenBy { it.col })

    fun row(d: Diag): String {
        val sev = if (d.severity == 1) "E " else "W "
        val msg = if (d.message.length > MESSAGE_MAX) d.message.take(MESSAGE_MAX - 1) + "\u2026" else d.message
        // THE CODE IS THE PART A READER SEARCHES FOR. A row that says what went wrong but not the token ("TAB", "TOML-DUP") leaves the
        // help text, the docs and the log line unfindable from the list; it is shown only when the checker gave one.
        val who = listOfNotNull(d.source?.takeIf { it.isNotBlank() }, d.code?.takeIf { it.isNotBlank() })
            .joinToString(" ")
            .let { if (it.isEmpty()) "" else "  \u2014 $it" }
        return sev + "${d.line + 1}:${d.col + 1}  " + msg + who
    }
}
