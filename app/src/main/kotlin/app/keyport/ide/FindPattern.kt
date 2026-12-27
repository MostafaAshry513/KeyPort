package app.keyport.ide

/**
 * The pattern the search engine is actually given, once "whole word" has had its say.
 *
 * WHOLE WORD IS A REGEX, SO IT HAS TO SAY SO. Neither Sora's searcher nor [FindIndex] has a whole-word switch: they have a
 * pattern, and a flag that says whether it is a regex. Asking for whole word therefore means wrapping the user's text in
 * word boundaries - which is a regex - and the caller has to move the engine into regex mode to match it. Doing that at
 * each call site instead of here is how the popup and the jump would end up disagreeing about what the same toggle means.
 *
 * WHAT IT DOES NOT DO. In regex mode the toggle is left alone: `\b` around a regex changes what the author of that regex
 * wrote in ways that depend on the regex, and quietly rewriting someone's expression is worse than not applying the
 * toggle - the palette's flag row says which flags are on. Whole word around a query with no word characters at all
 * (`++`, `->`) matches nothing, which is what a word boundary means; that is named here rather than special-cased.
 */
object FindPattern {
    /** The pattern to hand an engine, and whether that pattern is a regex. */
    data class Built(val pattern: String, val regex: Boolean)

    fun build(query: String, regex: Boolean, wholeWord: Boolean): Built {
        if (!wholeWord || regex || query.isEmpty()) return Built(query, regex)
        return Built("\\b" + Regex.escape(query) + "\\b", true)
    }
}
