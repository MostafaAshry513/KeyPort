package app.keyport.ide

/**
 * What one grammar index load produced: the index, how many grammars it registered, and the failure if it failed.
 *
 * A load that throws is a value here, not an exception to swallow. A broken index costs every grammar in it and
 * leaves the editor colouring that language as plain text, which on screen looks exactly like a build where the
 * grammar works - so the caller has to say what happened rather than fail quietly. The line below is the one
 * tools/qa/f13_grammar_rows.sh reads back out of logcat, so its shape is a contract with that script.
 */
data class GrammarLoad(val index: String, val grammars: Int, val error: Throwable?) {
    /** "tm: <index> -> N grammars", or "tm: <index> -> unreadable: <exception>: <message>". */
    val line: String
        get() {
            val outcome = error?.let { "unreadable: ${it.javaClass.simpleName}: ${it.message}" } ?: "$grammars grammars"
            return "tm: $index -> $outcome"
        }
}

/**
 * Loads one index through [load] and reports the result instead of throwing it away. [load] returns the grammars the
 * loader registered for that index, so the count is the registry's own answer and never a number written here: the
 * registry has `loadGrammars(String) : List`, and its size is what "N grammars" means.
 */
fun loadGrammarIndex(index: String, load: (String) -> List<*>): GrammarLoad =
    try {
        GrammarLoad(index, load(index).size, null)
    } catch (t: Throwable) {
        GrammarLoad(index, 0, t)
    }
