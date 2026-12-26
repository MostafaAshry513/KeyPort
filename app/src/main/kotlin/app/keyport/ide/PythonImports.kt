package app.keyport.ide

/**
 * PYTHON IMPORTS, SORTED AND DEDUPLICATED: the job isort does to the block at the top of a file.
 *
 * WHY THIS EXISTS. Black formats Python but does not order imports, and this app shipped black as the only Python
 * refactor besides rename - so a reader who moved a name between modules reordered the block by hand, or left it
 * unsorted. It is a pure function of the text so the rule can be asserted here rather than argued from the editor.
 *
 * THE RULE THAT MATTERS MORE THAN THE SORTING: IT REFUSES RATHER THAN GUESSES. A backslash continuation, a semicolon,
 * an import inside a conditional, a line it cannot attribute - each of those ends the block or refuses the whole file
 * with the reason. A rewriter that half-understands a file and reorders it anyway is worse than no rewriter, because the
 * result still runs and nobody reads it.
 *
 * WHAT IT DOES, stated once:
 *  - the block is the run of import statements at the top of the file, with the comments and blank lines between them;
 *  - a comment directly above a statement travels with it, and a comment separated from it by a blank line stays where
 *    the reader put it (the file's own header, at the top);
 *  - plain `import x` statements come before `from x import y` statements, each group ordered by module name and then
 *    by the statement's own text, so the order is total and the same file always produces the same result;
 *  - two statements with the same text collapse to one;
 *  - one blank line separates the block from the rest, and everything from the first line that is not part of the block
 *    to the end of the file is returned byte for byte.
 */
object PythonImports {

    data class Result(val text: String, val changed: Boolean, val reason: String)

    private class Stmt(val from: Boolean, val module: String, val lines: List<String>, val comments: List<String>) {
        val key: String get() = module.lowercase()
        val text: String get() = lines.joinToString("\n")
        /** Two statements are the same statement when their text matches with the whitespace runs collapsed. */
        val identity: String get() = text.replace(Regex("\\s+"), " ")
    }

    private fun isImportStart(t: String): Boolean =
        (t.startsWith("import ") || t == "import" || t.startsWith("from ")) && t == t.trimStart()

    /** The module a statement is about: `import a.b as c` and `from a.b import c` are both about `a.b`. */
    private fun moduleOf(first: String): String {
        val rest = if (first.startsWith("from ")) first.removePrefix("from ").trim() else first.removePrefix("import ").trim()
        return rest.substringBefore(" import ").substringBefore(',').substringBefore(' ').trim()
    }

    fun organize(source: String): Result {
        // The text is handled as lines with one flag for the final newline: a file that ends without one must not gain
        // one, and a file that ends with one must not gain a second.
        val endsWithNewline = source.endsWith("\n")
        val lines = source.removeSuffix("\n").split('\n')
        // The file's own header: leading blanks and comments, except the comments that sit directly above the first
        // import (no blank line between), which belong to that statement and move with it.
        var i = 0
        while (i < lines.size && (lines[i].isBlank() || lines[i].trimStart().startsWith("#"))) i++
        if (i >= lines.size || !isImportStart(lines[i].trim())) {
            // No top-level import above the first line of code: the file has none, or they are inside a conditional,
            // and either way this function has nothing to do.
            return Result(source, false, "no import statement at the top of the file")
        }
        val headerEnd = (0 until i).lastOrNull { lines[it].isBlank() } ?: -1
        val header = lines.subList(0, headerEnd + 1).toList()
        var pending = lines.subList(headerEnd + 1, i).toList().toMutableList()

        val stmts = ArrayList<Stmt>()
        var j = i
        var looseEnd: List<String> = emptyList()
        while (j < lines.size) {
            val raw = lines[j]
            val t = raw.trim()
            when {
                t.isEmpty() || t.startsWith("#") -> { pending.add(raw); j++ }
                isImportStart(t) -> {
                    if (t.contains('\\') || t.contains(';')) {
                        return Result(source, false, "line ${j + 1} uses a backslash or a semicolon, which this function does not read")
                    }
                    val stmtLines = ArrayList<String>()
                    stmtLines.add(raw)
                    var depth = raw.count { it == '(' } - raw.count { it == ')' }
                    j++
                    while (depth > 0 && j < lines.size) {
                        val cont = lines[j]
                        if (cont.trim().isEmpty() || cont.trim().startsWith("#")) break
                        stmtLines.add(cont)
                        depth += cont.count { it == '(' } - cont.count { it == ')' }
                        j++
                    }
                    if (depth > 0) return Result(source, false, "the import starting on line ${j - stmtLines.size + 1} has an unbalanced parenthesis")
                    val first = stmtLines.first().trim()
                    // The comments that came since the last statement travel with this one; blank lines do not.
                    val comments = pending.filter { it.trimStart().startsWith("#") }
                    pending = ArrayList()
                    stmts.add(Stmt(first.startsWith("from "), moduleOf(first), stmtLines, comments))
                }
                else -> { looseEnd = pending.toList(); break }
            }
        }
        if (stmts.isEmpty()) return Result(source, false, "no import statement at the top of the file")

        val ordered = stmts.sortedWith(compareBy({ it.from }, { it.key }, { it.text }))
        val seen = HashSet<String>()
        val kept = ordered.filter { seen.add(it.identity) }
        val removed = stmts.size - kept.size

        val body = ArrayList<String>()
        body.addAll(header)
        for (s in kept) {
            body.addAll(s.comments)
            body.addAll(s.lines)
        }
        for (l in looseEnd) if (l.isNotBlank()) body.add(l)
        // One blank line between the block and whatever follows, and none when nothing follows.
        val tail = lines.subList(j, lines.size).toList().dropWhile { it.isBlank() }
        if (tail.isNotEmpty()) { body.add(""); body.addAll(tail) }
        val text = body.joinToString("\n") + if (endsWithNewline) "\n" else ""
        val changed = text != source
        return Result(
            text, changed,
            when {
                !changed -> "already organized"
                removed > 0 -> "sorted, $removed duplicate(s) removed"
                else -> "sorted"
            },
        )
    }
}
