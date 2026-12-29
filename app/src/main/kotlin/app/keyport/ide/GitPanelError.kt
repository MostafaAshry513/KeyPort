package app.keyport.ide

/**
 * The sentence a git action the user asked for says when it did not happen.
 *
 * A tap that did nothing and said nothing reads exactly like a tap that worked, so a failure has to arrive as words.
 * git's own words are the ones to show - "nothing to commit, working tree clean", "fatal: not a git repository" - because
 * they are the sentence a user can act on. The exit code is what decided that something failed; it is never the answer.
 */
object GitPanelError {

    /**
     * git's own sentence from a failed action, or the exception's message when there are no words to show.
     *
     * A `fatal:`/`error:` line wins when there is one: that is where git puts the refusal. Otherwise the last non-blank
     * line is the outcome - a commit with nothing staged ends with "nothing to commit, working tree clean" and STARTS
     * with "On branch main", which says nothing about why the tap did nothing.
     */
    fun sentence(t: Throwable): String {
        // AN UNKNOWN KEEPS THE "Failed:" PREFIX AND SAYS WHAT IS UNKNOWN, because the prefix is what the panel's filter
        // looks for before it shows anything at all: dropping it would turn "we could not read this" into the silence
        // this whole series exists to remove. The sentence behind the prefix is the honest part.
        val unknown = t as? GitUnknown
        if (unknown != null) return "Failed: git ${unknown.args} - ${unknown.why}, so whether it ran is not known"
        val lines = ((t as? GitFailure)?.words ?: "").lineSequence().map { it.trim() }.filter { it.isNotEmpty() }.toList()
        val pick = lines.firstOrNull { it.startsWith("fatal:") || it.startsWith("error:") } ?: lines.lastOrNull()
        return "Failed: " + (pick ?: t.message ?: t.toString())
    }
}
