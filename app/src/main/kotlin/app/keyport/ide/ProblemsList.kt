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
    fun order(diags: List<Diag>): List<Diag> =
        diags.sortedWith(compareBy<Diag> { it.severity }.thenBy { it.line }.thenBy { it.col })

    fun row(d: Diag): String {
        val sev = if (d.severity == 1) "E " else "W "
        val msg = if (d.message.length > MESSAGE_MAX) d.message.take(MESSAGE_MAX - 1) + "\u2026" else d.message
        val who = d.source?.takeIf { it.isNotBlank() }?.let { "  \u2014 $it" }.orEmpty()
        return sev + "${d.line + 1}:${d.col + 1}  " + msg + who
    }
}
