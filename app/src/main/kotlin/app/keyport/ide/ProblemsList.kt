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

    fun row(d: Diag): String {
        val sev = if (d.severity == 1) "E " else "W "
        val msg = if (d.message.length > MESSAGE_MAX) d.message.take(MESSAGE_MAX - 1) + "\u2026" else d.message
        val who = d.source?.takeIf { it.isNotBlank() }?.let { "  \u2014 $it" }.orEmpty()
        return sev + "${d.line + 1}:${d.col + 1}  " + msg + who
    }
}
