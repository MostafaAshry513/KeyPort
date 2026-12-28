package app.keyport.ide

/**
 * Which languages take the scoped, keyword-aware completion path, and which keep the whole-buffer list.
 *
 * WHY THIS IS A FUNCTION AND NOT A CONDITION INSIDE Syntax.language. The condition there was "wrap when the file's
 * language has a snippet pack", written when the pack was the only thing SnippetLanguage published. ScopedWords and
 * KeywordTable came later, and neither of them is a pack, so a rule could exist for a language and never run: measured
 * on the tree before this, five scopes had a scope rule and never reached it - css, less, scss, groovy and php - so a
 * .php or .groovy file, which is code with functions in it, still offered every identifier in the file and another
 * function's locals, the exact defect the scoped list was written to fix.
 *
 * The defect was a condition written before the thing it now guards, and the reason it lasted is that nothing walked
 * the table: a language could be added to ScopedWords.BRACE and never reach it, and no test failed. The condition is a
 * predicate here so a test can ask it about every scope the editor can open, in both directions.
 *
 * Python is the one scope that never takes this path and is not an oversight: Syntax.language returns PythonLanguage
 * before this is consulted, because python has jedi and its own publishing. Makefile and markdown never take it either,
 * for a reason each rather than by accident: a Makefile's recipe lines are shell and its $(...) is expansion, so a brace
 * rule would be a rule about another language, and markdown has no identifiers to scope. Those three are named in
 * CompletionPathTest as a decision, so wrapping one is a deliberate edit to that list and not a set that quietly
 * changed.
 */
object CompletionPath {

    /** Whether a file in [scope] gets SnippetLanguage - scoped words, keywords and the snippet pack. */
    fun wraps(scope: String?): Boolean {
        if (scope == null) return false
        if (scope == "source.python") return false
        if (Snippets.forLanguage(Snippets.languageForScope(scope)).isNotEmpty()) return true
        return ScopedWords.handles(scope) || KeywordTable.keywordsFor(scope).isNotEmpty()
    }
}
