package app.keyport.ide

/**
 * Whether the caret sits right after a dot - the one state in which a snippet pack is not the answer to a request.
 *
 * WHY THE THIRD PUBLISHER NEEDS THIS. PythonCompletion asks [snippetsAllowedFor] before it builds a plan, and the comment
 * there records the measurement that made it ask: typing `o`, `s`, `.` in a python file logged jedi items=6, then 1, then
 * 0, and the popup that should have carried the object's members carried 12 snippets instead. SnippetLanguage - the
 * Language the editor installs for every file whose language has a snippet pack - published the pack unconditionally, so
 * the same defect was live in nine languages. After `foo.` the prefix CompletionHelper.computePrefix returns is empty,
 * and an empty prefix matches every snippet in the pack: measured over the nine scopes, 62 rows for `foo.`, none of them
 * a member.
 *
 * WHY IT READS ONE CHARACTER. The caller has a ContentReference, which is a CharSequence whose string form is the whole
 * document, so asking it for the text and indexing into it copies the buffer on every completion request to answer a
 * question about the single character before the caret. [charAt] is handed `content.charAt(line, column)` instead, which
 * touches one character and throws rather than guessing when the position is not in the document.
 *
 * WHICH WAY THIS MAY BE WRONG, and why an unreadable position answers false. A false answer shows the pack where it does
 * not belong: extra rows, the state before this file existed. A true answer where there is no dot hides the pack: rows a
 * person asked for, missing. Extra rows are noise and a missing list is the defect this lane keeps finding, so a caret at
 * the start of a line, or a position the reader refuses, answers false and leaves the pack alone.
 */
object SnippetDot {

    /** True when the character at [col] - 1, on the caret's line, is a dot. [col] counts characters from 0. */
    fun afterDot(col: Int, charAt: (Int) -> Char): Boolean {
        if (col <= 0) return false
        return try {
            charAt(col - 1) == '.'
        } catch (t: Throwable) {
            false
        }
    }
}
