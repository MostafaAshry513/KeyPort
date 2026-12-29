package app.keyport.ide

/**
 * The buffer's own words, limited to the ones that are visible at the caret.
 *
 * WHY. Completion in the languages with no language server is sora's IdentifierAutoComplete over the words in the
 * buffer, and that list is the whole file: measured on a 35-line Java file it offered `getName`'s own `name` inside
 * `hostCount`, and every local of every method everywhere. A completion list that offers a name which is not in scope
 * at the caret is worse than a shorter list, because the user has to read it to find out it is wrong.
 *
 * WHAT IT IS NOT. It is not a parser and it does not know types. It is the block a person can see: the innermost brace
 * pair around the caret for a brace language, the enclosing function for shell, and the caret's own indentation level
 * for yaml. Anything it cannot decide keeps the old behaviour - the whole buffer - because a wrong scope is worse than
 * no scope, and every rule here can only REMOVE words from the list that was already there.
 *
 * LUA NEEDED A BLOCK WALK RATHER THAN A LINE RULE. Its blocks are keyword-delimited and nest - an `if` inside a
 * function closes with its own `end` before the function does - so the shell rule's shape could not be reused: measured,
 * it dropped nothing at all, because the shell top-level helper counts brace depth and Lua has none. [LuaBlocks] counts
 * the keywords instead, and this file asks it where the enclosing function ends.
 *
 * THE LIMITS ARE NAMED RATHER THAN HIDDEN. Strings and comments are not masked, so a brace inside one is counted as a
 * brace; a language not in [BRACE] or in the two other rules keeps the whole buffer. Those are the cases a later patch
 * would fix, and each of them is a way this can offer too little rather than too much - which is the safe direction.
 */
object ScopedWords {

    /** Languages whose blocks are brace pairs, so the enclosing block is a brace pair. */
    private val BRACE = setOf(
        "source.kotlin", "source.java", "source.c", "source.cpp", "source.go", "source.rust",
        "source.js", "source.js.jsx", "source.ts", "source.tsx", "source.json", "source.json.comments",
        "source.css", "source.css.scss", "source.css.less", "source.groovy", "source.php",
    )

    /**
     * The words visible at [line]/[col] in [text], in the order they first appear, without duplicates.
     *
     * [line] and [col] are the editor's: zero-based line, and col in UTF-16 units, which is what the caret reports.
     */
    fun inScope(text: String, line: Int, col: Int, scope: String?): List<String> {
        // THE BRACE WALK COUNTS CHARACTERS, SO IT COUNTS A BRACE IN A STRING OR A COMMENT UNLESS THEY ARE MASKED.
        // Measured on a Java class with `"{"` in a string: inside the next method the list fell from 14 words to 2,
        // losing the caret's own local. BraceMask blanks them without moving a single offset.
        if (scope != null && scope in BRACE) {
            val masked = BraceMask.mask(text)
            return dedupe(blockWords(masked, line, col) + topLevelWords(masked))
        }
        if (scope == "source.shell") return dedupe(shellWords(text, line))
        if (scope == "source.lua") return dedupe(luaWords(text, line))
        if (scope == "source.ruby") return dedupe(rubyWords(text, line))
        if (scope == "source.yaml") return dedupe(yamlLevelWords(text, line))
        return dedupe(words(text))
    }

    /** Every scope this object has a rule for, so a caller - or a test - can walk the rule instead of trusting it. */
    fun rules(): Set<String> = BRACE + setOf("source.shell", "source.yaml", "source.lua", "source.ruby")

    /** Whether this scope has a scope rule at all. A scope without one keeps the whole buffer. */
    fun handles(scope: String?): Boolean = scope != null && scope in rules()

    /** One item for the popup: a word, and whether it came from the language's keyword table rather than the buffer. */
    data class Candidate(val word: String, val keyword: Boolean)

    /** How many of the buffer's own words this will offer. The base had no cap, so a large file could fill the popup. */
    const val MAX_WORDS = 50

    /**
     * The items completion should publish for [prefix] at [line]/[col], in the order they are shown.
     *
     * THE DECISION LIVES HERE SO IT CAN BE TESTED. SnippetLanguage's job is then to turn these into items and hand them
     * to the publisher, which is plumbing; everything that decides what a person sees is this function, and it is a
     * pure function of the text, the caret, the scope and the prefix.
     *
     * Keywords come first and are not counted against [maxWords]: a keyword is not something the file taught, so a
     * large buffer must not push `switch` out of the list. Only the buffer's own words are capped, which is why this
     * can add keywords to the list and can never remove a word the buffer already offered.
     *
     * An empty prefix offers nothing, which is the rule for the popup after a dot: the whole-buffer list on every dot
     * is the trap this replaces.
     */
    fun candidates(
        text: String,
        line: Int,
        col: Int,
        scope: String?,
        prefix: String,
        maxWords: Int = MAX_WORDS,
    ): List<Candidate> {
        if (prefix.isEmpty()) return emptyList()
        val out = ArrayList<Candidate>()
        val seen = HashSet<String>()
        for (w in KeywordTable.keywordsFor(scope)) {
            if (w == prefix || !seen.add(w) || !matches(prefix, w)) continue
            out.add(Candidate(w, true))
        }
        var added = 0
        for (w in inScope(text, line, col, scope)) {
            if (added >= maxWords) break
            if (w == prefix || !seen.add(w) || !matches(prefix, w)) continue
            out.add(Candidate(w, false))
            added++
        }
        return ranked(prefix, out)
    }

    /**
     * [candidates] in the order a popup should show them: keywords first, then the closest match first.
     *
     * WHY. [matches] accepts a prefix OR a subsequence, and until this existed the list kept whatever order it was built
     * in - keywords in table order, then the buffer's words in file order. Measured with `re` over a file holding
     * `rapier` above `readProperties`: the popup led with `rapier`, which only contains r-then-e, and put
     * `readProperties`, which starts with them, below it. A phone keyboard skips letters constantly, so the subsequence
     * tier has to exist; it must not outrank the answer that is literally the prefix.
     *
     * THE ORDER, in bands: the word that IS the prefix, then words that start with it, then words that only contain it
     * in order. Inside a band the tie-break is [FuzzyCompletionRank]'s - the narrowest window holding the typed
     * characters, then where that window starts - and then the order the words arrived in, so two runs agree.
     */
    private fun ranked(prefix: String, all: List<Candidate>): List<Candidate> {
        if (prefix.isEmpty() || all.size < 2) return all
        val lower = prefix.lowercase()
        data class Row(val c: Candidate, val index: Int, val band: Int, val width: Int, val start: Int)
        val rows = ArrayList<Row>(all.size)
        for ((i, c) in all.withIndex()) {
            val band = when {
                c.word == prefix -> 0
                c.word.startsWith(prefix, ignoreCase = true) -> 1
                else -> 2
            }
            val w = FuzzyCompletionRank.window(lower, c.word.lowercase())
            rows.add(Row(c, i, band, w?.let { it[1] - it[0] + 1 } ?: Int.MAX_VALUE, w?.get(0) ?: Int.MAX_VALUE))
        }
        rows.sortWith(compareBy<Row>({ if (it.c.keyword) 0 else 1 }, { it.band }, { it.width }, { it.start }, { it.index }))
        return rows.map { it.c }
    }

    /** [prefix] as a case-insensitive prefix of [w], or as its subsequence - the two tiers the base's filter used. */
    fun matches(prefix: String, w: String): Boolean {
        if (w.startsWith(prefix, ignoreCase = true)) return true
        var j = 0
        for (c in w) if (j < prefix.length && c.equals(prefix[j], ignoreCase = true)) j++
        return j == prefix.length
    }

    /** Identifiers in [s], in order, keeping one-letter runs because they are real names (`i`, `x`) in this codebase. */
    fun words(s: String): List<String> {
        val out = ArrayList<String>()
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (c.isLetter() || c == '_') {
                var j = i + 1
                while (j < s.length && (s[j].isLetterOrDigit() || s[j] == '_')) j++
                out.add(s.substring(i, j))
                i = j
            } else {
                i++
            }
        }
        return out
    }

    private fun dedupe(words: List<String>): List<String> {
        val seen = LinkedHashSet<String>()
        for (w in words) if (w.isNotEmpty()) seen.add(w)
        return seen.toList()
    }

    /** The offset of a zero-based line/column pair, or the text's length when the position is past the end. */
    private fun offsetOf(text: String, line: Int, col: Int): Int {
        var l = 0
        var i = 0
        while (i < text.length && l < line) {
            if (text[i] == '\n') l++
            i++
        }
        return (i + col).coerceAtMost(text.length)
    }

    /**
     * The words visible inside the brace pairs that enclose the caret, innermost first, plus the file's top level.
     *
     * A CLASS FIELD IS VISIBLE IN EVERY METHOD AND ANOTHER METHOD'S LOCAL IS NOT, and that difference is the whole rule:
     * taking the enclosing blocks' bodies wholesale would include every method of the class, which is the list this
     * replaces. So the innermost block contributes its whole body and its header line - where a method's name and
     * parameters are - and each block outside it contributes only its own direct text, the declarations and signatures
     * that sit outside any nested brace. A body that could not see its own signature, or a method that could not see its
     * class's fields, would be a worse list than the one this replaces.
     */
    private fun blockWords(text: String, line: Int, col: Int): List<String> {
        val at = offsetOf(text, line, col)
        val blocks = enclosingBlocks(text, at)
        val out = ArrayList<String>()
        if (blocks.isNotEmpty()) {
            val inner = blocks[0]
            out.addAll(words(headerLine(text, inner[0])))
            // THE INNERMOST BLOCK CONTRIBUTES ITS DIRECT WORDS, LIKE EVERY OTHER ENCLOSING BLOCK. It used to contribute
            // everything inside it, and the words inside a block that does not enclose the caret are not in scope:
            // measured on a two-method class with the caret at class-body level, the popup offered `alpha` and `beta`,
            // the locals of both methods - the exact defect the scoped list exists to remove - and inside a method it
            // offered a local declared in a nested `if` block.
            //
            // Nothing in scope is lost by this: a word inside a nested block is either out of scope, or the caret is in
            // that block too and it is the innermost one. Measured in both directions on a Java class body, a method
            // with a nested block, a Kotlin `when` with two branches, an Allman-brace method and a lambda whose
            // parameters are on their own line.
            out.addAll(directWords(text, inner[0] + 1, inner[1].coerceAtMost(text.length)))
            for (k in 1 until blocks.size) {
                out.addAll(words(headerLine(text, blocks[k][0])))
                out.addAll(directWords(text, blocks[k][0] + 1, blocks[k][1]))
            }
        }
        out.addAll(topLevelWords(text))
        return out
    }

    /** The brace pairs around [at], innermost first: `[open, close]` offsets. */
    private fun enclosingBlocks(text: String, at: Int): List<IntArray> {
        val out = ArrayList<IntArray>()
        var search = at
        while (true) {
            var depth = 0
            var open = -1
            var i = search - 1
            while (i >= 0) {
                when (text[i]) {
                    '}' -> depth++
                    '{' -> {
                        if (depth == 0) { open = i; break }
                        depth--
                    }
                }
                i--
            }
            if (open < 0) break
            var d = 0
            var close = text.length
            var j = open + 1
            while (j < text.length) {
                when (text[j]) {
                    '{' -> d++
                    '}' -> {
                        if (d == 0) { close = j; break }
                        d--
                    }
                }
                j++
            }
            if (open >= at || close < at) break   // not actually enclosing the caret
            out.add(intArrayOf(open, close))
            search = open
            if (out.size > 32) break              // a pathological file must not walk forever
        }
        return out
    }

    /** The words between [from] and [to] that sit outside any nested brace: a block's own declarations and signatures. */
    private fun directWords(text: String, from: Int, to: Int): List<String> {
        val out = ArrayList<String>()
        var depth = 0
        var start = from
        var i = from
        while (i < to && i < text.length) {
            when (text[i]) {
                '{' -> { if (depth == 0) out.addAll(words(text.substring(start, i))); depth++ }
                '}' -> { depth--; if (depth == 0) start = i + 1 }
            }
            i++
        }
        if (depth == 0) out.addAll(words(text.substring(start, to.coerceAtMost(text.length))))
        return out
    }

    /**
     * The words at the file's top level: everything outside every brace pair, which is where the package, the imports
     * and a class's own signature sit.
     *
     * This is the second half of the rule above, and it is why the walk is not simply "the enclosing braces": a class
     * field or a method signature sits in the class body, outside any method brace, so a method that could only see its
     * own body would not see its class's fields. A file with an unbalanced brace contributes its remainder rather than
     * nothing, which errs towards offering too much - the safe direction for a list that is only ever a candidate.
     */
    private fun topLevelWords(text: String): List<String> {
        val out = ArrayList<String>()
        var depth = 0
        var start = 0
        var i = 0
        while (i < text.length) {
            when (text[i]) {
                '{' -> {
                    if (depth == 0) out.addAll(words(text.substring(start, i)))
                    depth++
                }
                '}' -> {
                    depth--
                    if (depth == 0) start = i + 1
                }
            }
            i++
        }
        if (depth == 0) out.addAll(words(text.substring(start.coerceAtMost(text.length))))
        return out
    }

    /** The line a block opened on, from its start to the brace. */
    private fun headerLine(text: String, open: Int): String = text.substring(text.lastIndexOf('\n', open - 1) + 1, open)

    /**
     * The words visible at [line] in a shell script: the enclosing function's body plus the script's top level.
     *
     * The boundaries come from [ShellBlocks], because a nested brace group inside a function closes with its own `}`
     * and the previous rule took that as the function's end - measured, it offered `deploy()`'s locals inside
     * `other()`, which is the unsafe direction. Outside every function the whole script is visible.
     */
    private fun shellWords(text: String, line: Int): List<String> {
        val lines = text.split('\n')
        if (line !in lines.indices) return words(text)
        val out = ArrayList<String>()
        val f = ShellBlocks.enclosingFunction(text, line)
        if (f != null) {
            val last = if (f.close < 0) lines.size - 1 else f.close
            for (i in f.open..last) out.addAll(words(lines[i]))
        }
        for (i in ShellBlocks.topLevelLines(text)) out.addAll(words(lines[i]))
        return out
    }

    /**
     * The words visible at [line] in a Lua file: the enclosing function's header and body, plus the module's top level.
     *
     * The block walk is [LuaBlocks], because a line rule cannot see that an `if` inside a function closes with its own
     * `end`. Outside every function the whole file is visible, which is what a Lua module's top level is.
     */
    private fun rubyWords(text: String, line: Int): List<String> {
        val lines = text.split('\n')
        if (line !in lines.indices) return words(text)
        val out = ArrayList<String>()
        val d = RubyBlocks.enclosingDef(text, line)
        if (d != null) {
            out.addAll(words(lines[d.open]))
            val last = if (d.close < 0) lines.size - 1 else d.close
            for (i in d.open + 1..last) out.addAll(words(lines[i]))
        }
        for (i in RubyBlocks.outsideEveryDef(text)) out.addAll(words(lines[i]))
        return out
    }

    private fun luaWords(text: String, line: Int): List<String> {
        val lines = text.split('\n')
        if (line !in lines.indices) return words(text)
        val f = LuaBlocks.enclosingFunction(text, line) ?: return words(text)
        val out = ArrayList<String>()
        out.addAll(words(lines[f.open]))
        val last = if (f.close < 0) lines.size - 1 else f.close
        for (i in f.open + 1..last) out.addAll(words(lines[i]))
        for (i in LuaBlocks.topLevelLines(text)) out.addAll(words(lines[i]))
        return out
    }

    /**
     * The words on the caret's own indentation level and the levels above it.
     *
     * In a yaml file the names a reader wants are the keys at the caret's level and its ancestors - the sibling keys of
     * the block being written, and the key that owns it. A deeper block's values belong to a different node and are not
     * offered.
     */
    private fun yamlLevelWords(text: String, line: Int): List<String> {
        val lines = text.split('\n')
        if (line !in lines.indices) return emptyList()
        val caretIndent = lines[line].takeWhile { it == ' ' }.length
        val out = ArrayList<String>()
        for (l in lines) {
            val indent = l.takeWhile { it == ' ' }.length
            if (indent <= caretIndent) out.addAll(words(l))
        }
        return out
    }
}
