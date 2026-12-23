package app.keyport.ide

/**
 * What an answer with no location means, as a decision that can be tested without an Activity.
 *
 * The server answers [] when it has nowhere to send the caret, and that is three different facts: the symbol is not
 * defined, the file does not parse, or the document was never given to the server. A user acts differently on each, so the
 * app says which - and it has to say it about the buffer as it is now, not as the last checker run left it.
 *
 * WHY THIS IS ITS OWN OBJECT. The decision reads two inputs - the tab's cached diagnostics and the current buffer - and
 * the interesting case is a cache that is out of date, which cannot be produced on a device without racing a debounce. Here
 * both inputs are arguments, so the three cases are three assertions on the host instead of a flaky row.
 *
 * [checkCurrent] is called ONLY when the cached list carries no parse error. Trusting a list that already names the parse
 * error is an optimisation, and an unproved optimisation is how a stale fact comes back, so the test asserts that the
 * re-check did not happen on that path.
 */
object NoAnswer {
    enum class Kind { PARSE, NOT_SENT, PLAIN }

    data class Decision(val kind: Kind, val parse: Diag? = null)

    fun decide(cached: List<Diag>, sent: Boolean, checkCurrent: () -> List<Diag>): Decision {
        Problems.parseError(cached)?.let { return Decision(Kind.PARSE, it) }
        // A CHECKER THAT THREW IS NOT A PARSE ERROR. It says the app could not look, which is not a fact about the user's
        // file, so it must not become "this file does not parse" - the decision stays total and falls through to the two
        // sentences that are true without a checker.
        val fresh = try { checkCurrent() } catch (_: Throwable) { emptyList() }
        Problems.parseError(fresh)?.let { return Decision(Kind.PARSE, it) }
        return if (sent) Decision(Kind.PLAIN) else Decision(Kind.NOT_SENT)
    }
}
