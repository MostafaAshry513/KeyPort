package app.keyport.ide

/**
 * WHETHER THE CARET IS ON OR BESIDE A NAME, decided away from the editor so it can be tested without one.
 *
 * This is the client's decision and not the server's. Measured on pylsp 1.15.0 / jedi 0.19.2: a hover on a BLANK line
 * answers a real docstring ("A widget.") for a symbol that is not there, and a position with no symbol answers
 * {"contents": ""}. So a client that shows whatever came back non-empty pops the wrong text with confidence, and the
 * only thing that can stop it is knowing what the caret is pointing at before the question is asked.
 *
 * A DIGIT COUNTS, and that is measured rather than loose: hovering 42 answers int's docstring, because jedi infers the
 * literal's type, and hovering a name that infers to int answers the same page. A bare number is therefore a real
 * answer about the thing under the caret, and rejecting it would need a rule that also has to keep x1, foo2 and _3d -
 * an identifier that STARTS with a digit is the only thing that could be told apart, and on this server it answers
 * like any other name. The rule is "a name is here", which is exactly what this predicate asks.
 *
 * THE COLUMN IS THE CARET'S LEFT EDGE, so a caret just past the end of a name is still on it - which is where a caret
 * lands when someone types a name and then asks for docs - and a caret in the MIDDLE of a name (the 1 of x1) is on it
 * too, because the character under the caret is part of the same run.
 */
object HoverTarget {
    fun underCaret(lineText: String, col: Int): Boolean {
        fun name(i: Int): Boolean =
            i >= 0 && i < lineText.length && (lineText[i].isLetterOrDigit() || lineText[i] == '_')
        return name(col) || name(col - 1)
    }

    /**
     * WHAT THE BAR SHOWS: the name the answer is about, FIRST, then the answer.
     *
     * The bar used to show the server's reply alone, and on pylsp the reply for a name that infers to int is int's
     * documentation - so a reader pointing at `x` was shown a confident page about int with nothing saying which name
     * produced it. Measured on pylsp 1.15.0 / jedi 0.19.2: `x = 42` hovers as int's docstring on the `x`, on the `4`
     * and on the `2`, and a bare parameter in `return a` answers the same page, so the CONTENT cannot tell a type
     * answer from a symbol answer and a rule that tried would be wrong on the next server.
     *
     * The name is a fact the client already has - it just decided there is one under the caret - so it costs nothing
     * and it is always true. It goes first because the reader's question is "what am I pointing at", and it is shown
     * even when the answer is "No info", which is the case that most needs to say what it is about.
     */
    fun bar(name: String, body: String): String = if (name.isBlank()) body else name + "\n" + body
}
