package app.keyport.ide

/**
 * Is this line a comment, in this language?
 *
 * ONE PREDICATE, TWO COMMANDS. `Go: Next Comment` walks to the next comment line and `Edit: Select the Comment Block`
 * selects the run of them; both have to agree on what a comment line is, and a second copy of the rule would drift the
 * first time a language gained a prefix. The prefix and the block delimiters come from [CommentSyntax] - the same table
 * the comment commands use - so a language that gains a prefix gains both commands.
 *
 * WHAT IS A COMMENT LINE. A line whose first non-space text starts with the language's line prefix (a hash, two
 * slashes, two dashes), or with its block opener, or with the conventional star continuation of a block, or with its
 * block closer. The star case skips the closer because a closer is matched by the closer rule and matching it twice
 * would make the predicate's answer depend on the order of the checks.
 *
 * A LANGUAGE WITH NO COMMENT ANSWERS FALSE FOR EVERY LINE, which is the truth: there is no comment line to find.
 */
object CommentLines {
    fun isComment(line: String, scope: String?): Boolean {
        val prefix = CommentSyntax.linePrefix(scope)
        val block = CommentSyntax.block(scope)
        if (prefix == null && block == null) return false
        val t = line.trimStart()
        if (t.isEmpty()) return false
        if (prefix != null && t.startsWith(prefix.trim())) return true
        if (block != null) {
            val open = block.first.trim()
            val close = block.second.trim()
            if (open.isNotEmpty() && t.startsWith(open)) return true
            if (t.startsWith("*") && !t.startsWith("*/")) return true
            if (close.isNotEmpty() && t.startsWith(close)) return true
        }
        return false
    }
}
