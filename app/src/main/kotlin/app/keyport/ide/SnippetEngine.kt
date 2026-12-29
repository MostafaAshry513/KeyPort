package app.keyport.ide

import java.util.Calendar
import java.util.Locale
import java.util.UUID

/*
 * VS Code style snippet engine. Pure Kotlin/JVM.
 *
 * Supported syntax:
 *   $1  ${1}  ${1:default}  ${1|a,b,c|}  $0
 *   nested placeholders in defaults:  ${1:foo ${2:bar}}
 *   mirrors: same index used twice (later ones copy the first default)
 *   variables: $NAME ${NAME} ${NAME:fallback}
 *   escapes: \$  \}  \\
 *
 * Quick use:
 *   val e = SnippetEngine.expand("def \${1:name}(\${2:args}):\n\t\$0")
 *   e.text ; e.tabStops (in navigation order, $0 last)
 *
 *   val r = SnippetEngine.expandAll(buffer, cursor, "python")   // "ifmain<Tab>"
 *   r?.text ; r?.stops ; r?.cursor
 *   val s = SnippetSession(r.stops) ; s.next() / s.prev() -> TabRange (selection)
 */

/** One occurrence of a tab stop. start/end are offsets into the text. */
data class TabStop(
    val index: Int,
    val start: Int,
    val end: Int,
    val placeholder: String = "",
    val choices: List<String> = emptyList()
) {
    val isFinal get() = index == 0
}

data class Expansion(
    val text: String,
    /** All occurrences ordered for navigation: 1,2,3.. then 0 (always present, implicit at end). */
    val tabStops: List<TabStop>
) {
    /** Navigation groups: mirrors of one index are one group. First element is the primary one. */
    val groups: List<List<TabStop>>
        get() = tabStops.groupBy { it.index }.entries
            .sortedBy { if (it.key == 0) Int.MAX_VALUE else it.key }
            .map { it.value }
}

data class SnippetContext(
    val filename: String? = null,
    val selectedText: String = "",
    val clipboard: String = "",
    val currentLine: String = "",
    /** The word the caret is inside or beside, which is what ${TM_CURRENT_WORD} means. */
    val currentWord: String = "",
    val lineIndex: Int = 0,
    val now: () -> Long = { System.currentTimeMillis() },
    val indentUnit: String = "    "
)

data class Snippet(
    val prefix: String,
    val name: String,
    val body: String,
    val description: String = ""
)

/** Result of inserting a snippet into a buffer. Offsets are absolute in [text]. */
data class InsertResult(
    val text: String,
    /** Where to put the caret / selection first: first stop (or $0). */
    val cursor: Int,
    val selectionEnd: Int,
    val stops: List<TabStop>,
    val replacedStart: Int,
    val replacedEnd: Int
)

data class TabRange(val index: Int, val start: Int, val end: Int, val mirrors: List<IntRange>, val choices: List<String>)

/** A choice being replaced: put [text] where [start]..[end] is. The caller owns the buffer, so it does the edit. */
data class ChoiceSwap(val start: Int, val end: Int, val text: String)

object SnippetEngine {

    /**
     * An expansion's tab stops moved to where the expansion was placed in the document.
     *
     * The popup inserts a body at (line, column - prefixLength) and the stops come back relative to the body, so every
     * one of them has to be shifted by the body's start before the editor can select it. Pure, and tested: a stop that
     * lands one character out selects the wrong text, which is the kind of defect a device row would blame on the popup.
     */
    fun placeStops(ex: Expansion, base: Int): List<TabStop> =
        ex.tabStops.map { it.copy(start = base + it.start, end = base + it.end) }


    // ------------------------------------------------------------------ AST
    private sealed class Node {
        class Lit(val s: String) : Node()
        class Stop(val index: Int, val children: List<Node>, val choices: List<String>) : Node()
        class Var(val name: String, val children: List<Node>?) : Node()
    }

    private class Parser(val s: String) {
        var i = 0

        fun parse(untilBrace: Boolean): List<Node> {
            val out = ArrayList<Node>()
            val lit = StringBuilder()
            fun flush() { if (lit.isNotEmpty()) { out.add(Node.Lit(lit.toString())); lit.setLength(0) } }
            while (i < s.length) {
                val c = s[i]
                if (c == '\\' && i + 1 < s.length && s[i + 1] in "$}\\") {
                    lit.append(s[i + 1]); i += 2; continue
                }
                if (untilBrace && c == '}') { flush(); return out }
                if (c == '$') {
                    val n = parseDollar()
                    if (n == null) { lit.append('$'); i++ } else { flush(); out.add(n) }
                    continue
                }
                lit.append(c); i++
            }
            flush()
            return out
        }

        /** s[i] == '$'. Returns node and advances i, or null (leaving i) when not a valid form. */
        private fun parseDollar(): Node? {
            val st = i
            var j = i + 1
            if (j >= s.length) return null
            val c = s[j]
            if (c.isDigit()) {
                var k = j
                while (k < s.length && s[k].isDigit()) k++
                val n = s.substring(j, k).toIntOrNull() ?: return null   // too many digits: not a tab stop, keep the text
                i = k
                return Node.Stop(n, emptyList(), emptyList())
            }
            if (c.isLetter() || c == '_') {
                var k = j
                while (k < s.length && (s[k].isLetterOrDigit() || s[k] == '_')) k++
                i = k
                return Node.Var(s.substring(j, k), null)
            }
            if (c == '{') {
                j++
                // number
                var k = j
                while (k < s.length && s[k].isDigit()) k++
                if (k > j) {
                    val idx = s.substring(j, k).toIntOrNull() ?: return null
                    if (k < s.length && s[k] == '}') { i = k + 1; return Node.Stop(idx, emptyList(), emptyList()) }
                    if (k < s.length && s[k] == ':') {
                        i = k + 1
                        val kids = parse(true)
                        if (i >= s.length) { i = st; return null }
                        i++ // }
                        return Node.Stop(idx, kids, emptyList())
                    }
                    if (k < s.length && s[k] == '|') {
                        val e = s.indexOf("|}", k + 1)
                        if (e < 0) { i = st; return null }
                        val ch = s.substring(k + 1, e).split(',').map { it.trim() }
                        i = e + 2
                        return Node.Stop(idx, listOf(Node.Lit(ch.firstOrNull() ?: "")), ch)
                    }
                    i = st; return null
                }
                // variable
                if (j < s.length && (s[j].isLetter() || s[j] == '_')) {
                    k = j
                    while (k < s.length && (s[k].isLetterOrDigit() || s[k] == '_')) k++
                    val name = s.substring(j, k)
                    if (k < s.length && s[k] == '}') { i = k + 1; return Node.Var(name, null) }
                    if (k < s.length && s[k] == ':') {
                        i = k + 1
                        val kids = parse(true)
                        if (i >= s.length) { i = st; return null }
                        i++
                        return Node.Var(name, kids)
                    }
                }
            }
            i = st
            return null
        }
    }

    // ------------------------------------------------------------------ render

    private fun flatten(nodes: List<Node>, ctx: SnippetContext, defaults: Map<Int, String>): String {
        val sb = StringBuilder()
        for (n in nodes) when (n) {
            is Node.Lit -> sb.append(n.s)
            is Node.Stop -> {
                val inner = flatten(n.children, ctx, defaults)
                sb.append(if (inner.isNotEmpty()) inner else defaults[n.index] ?: "")
            }
            is Node.Var -> sb.append(resolveVar(n, ctx, defaults))
        }
        return sb.toString()
    }

    private fun resolveVar(v: Node.Var, ctx: SnippetContext, defaults: Map<Int, String>): String {
        val r = variable(v.name, ctx)
        if (r != null && (r.isNotEmpty() || v.children == null)) return r
        if (v.children != null) return flatten(v.children, ctx, defaults)
        return v.name // unknown variable: VS Code inserts the name
    }

    private val MONTHS = arrayOf("January", "February", "March", "April", "May", "June", "July",
        "August", "September", "October", "November", "December")
    private val DAYS = arrayOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")

    private fun two(n: Int) = if (n < 10) "0$n" else n.toString()

    fun variable(name: String, ctx: SnippetContext): String? {
        val cal = Calendar.getInstance().apply { timeInMillis = ctx.now() }
        val file = ctx.filename?.substringAfterLast('/')
        return when (name) {
            "CURRENT_YEAR" -> cal.get(Calendar.YEAR).toString()
            "CURRENT_YEAR_SHORT" -> two(cal.get(Calendar.YEAR) % 100)
            "CURRENT_MONTH" -> two(cal.get(Calendar.MONTH) + 1)
            "CURRENT_MONTH_NAME" -> MONTHS[cal.get(Calendar.MONTH)]
            "CURRENT_MONTH_NAME_SHORT" -> MONTHS[cal.get(Calendar.MONTH)].take(3)
            "CURRENT_DATE" -> two(cal.get(Calendar.DAY_OF_MONTH))
            "CURRENT_DAY_NAME" -> DAYS[cal.get(Calendar.DAY_OF_WEEK) - 1]
            "CURRENT_DAY_NAME_SHORT" -> DAYS[cal.get(Calendar.DAY_OF_WEEK) - 1].take(3)
            "CURRENT_HOUR" -> two(cal.get(Calendar.HOUR_OF_DAY))
            "CURRENT_MINUTE" -> two(cal.get(Calendar.MINUTE))
            "CURRENT_SECOND" -> two(cal.get(Calendar.SECOND))
            "CURRENT_SECONDS_UNIX" -> (ctx.now() / 1000).toString()
            "TM_FILENAME" -> file ?: ""
            "TM_FILENAME_BASE" -> file?.substringBeforeLast('.') ?: ""
            "TM_DIRECTORY" -> ctx.filename?.substringBeforeLast('/', "") ?: ""
            "TM_FILEPATH" -> ctx.filename ?: ""
            "TM_SELECTED_TEXT" -> ctx.selectedText
            "TM_CURRENT_LINE" -> ctx.currentLine
            "TM_CURRENT_WORD" -> ctx.currentWord
            "TM_LINE_INDEX" -> ctx.lineIndex.toString()
            "TM_LINE_NUMBER" -> (ctx.lineIndex + 1).toString()
            "CLIPBOARD" -> ctx.clipboard
            "UUID" -> UUID.randomUUID().toString()
            "RANDOM" -> String.format(Locale.ROOT, "%06d", (Math.random() * 1_000_000).toInt())
            "RANDOM_HEX" -> String.format(Locale.ROOT, "%06x", (Math.random() * 0xFFFFFF).toInt())
            "LINE_COMMENT" -> lineComment(file)
            "BLOCK_COMMENT_START" -> if (lineComment(file) == "#") "" else "/*"
            "BLOCK_COMMENT_END" -> if (lineComment(file) == "#") "" else "*/"
            else -> null
        }
    }

    private fun lineComment(file: String?): String {
        val ext = file?.substringAfterLast('.', "")?.lowercase() ?: ""
        return when (ext) {
            "py", "sh", "bash", "rb", "yml", "yaml", "toml" -> "#"
            "lua", "sql" -> "--"
            else -> "//"
        }
    }

    /** Parse and render a snippet body (no buffer context). */
    fun expand(snippet: String, ctx: SnippetContext = SnippetContext()): Expansion {
        val nodes = Parser(snippet).parse(false)

        // first non-empty default per index (for mirrors)
        val defaults = HashMap<Int, String>()
        fun scan(l: List<Node>) {
            for (n in l) if (n is Node.Stop) {
                if (n.children.isNotEmpty() && !defaults.containsKey(n.index)) {
                    val t = flatten(n.children, ctx, defaults)
                    if (t.isNotEmpty()) defaults[n.index] = t
                }
                scan(n.children)
            } else if (n is Node.Var && n.children != null) scan(n.children)
        }
        scan(nodes)
        val choicesByIdx = HashMap<Int, List<String>>()
        fun scanCh(l: List<Node>) {
            for (n in l) if (n is Node.Stop) {
                if (n.choices.isNotEmpty() && !choicesByIdx.containsKey(n.index)) choicesByIdx[n.index] = n.choices
                scanCh(n.children)
            }
        }
        scanCh(nodes)

        val sb = StringBuilder()
        val stops = ArrayList<TabStop>()

        fun render(l: List<Node>) {
            for (n in l) when (n) {
                is Node.Lit -> sb.append(n.s.replace("\t", ctx.indentUnit))
                is Node.Var -> {
                    val r = variable(n.name, ctx)
                    if (r != null && (r.isNotEmpty() || n.children == null)) sb.append(r)
                    else if (n.children != null) render(n.children)
                    else sb.append(n.name)
                }
                is Node.Stop -> {
                    val start = sb.length
                    if (n.children.isNotEmpty()) render(n.children)
                    if (sb.length == start) {
                        val d = defaults[n.index]
                        if (d != null) sb.append(d.replace("\t", ctx.indentUnit))
                    }
                    val ch = if (n.choices.isNotEmpty()) n.choices else choicesByIdx[n.index] ?: emptyList()
                    stops.add(TabStop(n.index, start, sb.length, sb.substring(start), ch))
                }
            }
        }
        render(nodes)

        if (stops.none { it.index == 0 }) stops.add(TabStop(0, sb.length, sb.length))
        // navigation order: by index (0 last), then position
        val ordered = stops.sortedWith(compareBy({ if (it.index == 0) Int.MAX_VALUE else it.index }, { it.start }))
        return Expansion(sb.toString(), ordered)
    }

    /**
     * Insert [snippet] into [text] replacing [replaceStart, replaceEnd). Continuation lines get
     * the indentation of the line where the insert happens.
     */
    fun insert(
        text: String, replaceStart: Int, replaceEnd: Int, snippet: String,
        ctx: SnippetContext = SnippetContext()
    ): InsertResult {
        val lineStart = text.lastIndexOf('\n', maxOf(0, replaceStart - 1)).let { if (replaceStart == 0) 0 else it + 1 }
        val indent = text.substring(lineStart, replaceStart).takeWhile { it == ' ' || it == '\t' }
        val c2 = ctx.copy(
            currentLine = ctx.currentLine.ifEmpty { text.substring(lineStart).substringBefore('\n') },
            lineIndex = if (ctx.lineIndex != 0) ctx.lineIndex else text.substring(0, lineStart).count { it == '\n' }
        )
        val e = expand(snippet, c2)
        // re-indent: map offsets through inserted indentation
        val sb = StringBuilder()
        val map = IntArray(e.text.length + 1)
        for (k in e.text.indices) {
            map[k] = sb.length
            sb.append(e.text[k])
            if (e.text[k] == '\n') sb.append(indent)
        }
        map[e.text.length] = sb.length
        val body = sb.toString()
        val newText = text.substring(0, replaceStart) + body + text.substring(replaceEnd)
        val stops = e.tabStops.map {
            it.copy(start = replaceStart + map[it.start], end = replaceStart + map[it.end])
        }
        val first = stops.first()
        return InsertResult(newText, first.start, first.end, stops, replaceStart, replaceStart + body.length)
    }

    /**
     * The context a snippet is expanded in, built from what the editor knows: the file it is editing, the
     * line the caret is on, and the selection if there is one.
     *
     * WHY THIS EXISTS AS A FUNCTION. Every caller used to pass SnippetContext(indentUnit = ...) and nothing
     * else, so $TM_FILENAME, $TM_FILEPATH, $TM_DIRECTORY, $TM_SELECTED_TEXT and $TM_CURRENT_LINE all expanded
     * to the empty string - a snippet that says "#!/bin/sh\n# $TM_FILENAME" wrote a comment with nothing after
     * the # and reported nothing. Silent wrong output is worse than a missing feature: the user trusts it.
     *
     * [filePath] is the whole path or, when the buffer has no path (an untitled tab, which is the common case
     * on a phone), the name it was given; $TM_FILEPATH expands to exactly that, and $TM_DIRECTORY to the part
     * before the last '/' (empty when there is none). [selection] is inclusive, like the editor's own, and an
     * absent selection expands $TM_SELECTED_TEXT to "" - deliberately, and the tests tell that empty apart
     * from a variable that was never filled.
     *
     * The clipboard is NOT read here. Reading it is a binder round-trip on every Tab and nothing in the
     * shipped packs names $CLIPBOARD; a caller that wants it passes it in.
     */
    fun contextFor(
        filePath: String?,
        text: String,
        cursor: Int,
        selection: IntRange? = null,
        clipboard: String = "",
        indentUnit: String = "    ",
        now: () -> Long = { System.currentTimeMillis() }
    ): SnippetContext {
        val c = cursor.coerceIn(0, text.length)
        val lineStart = if (c == 0) 0 else text.lastIndexOf('\n', c - 1) + 1
        val line = text.substring(lineStart).substringBefore('\n')
        val lineIndex = text.substring(0, lineStart).count { it == '\n' }
        // THE WORD THE CARET IS IN, from the caret outwards in both directions, because a caret in the middle of a word
        // and a caret at either end of it name the same word. Letters, digits and underscore, the set the rest of the
        // engine treats as an identifier.
        // A CARET THAT IS NOT ON A WORD CHAR NAMES NO WORD, which is what TM_CURRENT_WORD means: whitespace beside a word
        // is not part of it, and returning the neighbour there would make the variable answer for a place the caret is
        // not. So the word is expanded from a caret that is inside one, and is empty otherwise.
        fun wordChar(ch: Char) = ch.isLetterOrDigit() || ch == '_'
        var word = ""
        if (c < text.length && wordChar(text[c])) {
            var wl = c
            while (wl > lineStart && wordChar(text[wl - 1])) wl--
            var wr = c
            val lineEnd = minOf(text.indexOf('\n', lineStart).let { if (it < 0) text.length else it }, text.length)
            while (wr < lineEnd && wordChar(text[wr])) wr++
            word = text.substring(wl, wr)
        }
        val sel = selection?.let {
            val a = it.first.coerceIn(0, text.length)
            val b = (it.last + 1).coerceIn(0, text.length)
            if (b > a) text.substring(a, b) else ""
        } ?: ""
        return SnippetContext(
            filename = filePath,
            selectedText = sel,
            clipboard = clipboard,
            currentLine = line,
            currentWord = word,
            lineIndex = lineIndex,
            now = now,
            indentUnit = indentUnit
        )
    }

    /**
     * Tab-trigger: take the word before [cursor], find a snippet with that prefix for [language]
     * (python/kotlin/js or file extension) and expand it in place. Returns null when no snippet matches.
     * Extra user snippets are checked first.
     */
    fun expandAll(
        text: String, cursor: Int, language: String = "python",
        ctx: SnippetContext = SnippetContext(),
        extra: List<Snippet> = emptyList()
    ): InsertResult? {
        val c = cursor.coerceIn(0, text.length)
        var s = c
        while (s > 0 && (text[s - 1].isLetterOrDigit() || text[s - 1] == '_')) s--
        if (s == c) return null
        val word = text.substring(s, c)
        val sn = (extra + Snippets.forLanguage(language)).firstOrNull { it.prefix == word } ?: return null
        return insert(text, s, c, sn.body, ctx)
    }

    /** One row a completion popup can show for a snippet. */
    data class SnippetRow(
        val label: String, val detail: String, val body: String, val plain: String,
        /** True for a row from the language's pack, false for a word. A caller publishes snippets only - see [publishPlan]. */
        val isSnippet: Boolean = false,
    )

    /**
     * What a popup should add, and which of the caller's own words it must not add again.
     *
     * The merge used to return the server's words as rows as well as the snippets, and both callers publish their own
     * words first - so every word was offered twice, the second time as a plain-text row whose detail read "snippet: ".
     * One function owns both halves now: [rows] are the snippet rows to publish, [covered] are the labels the caller
     * must skip because a snippet already carries that text.
     */
    data class PublishPlan(val rows: List<SnippetRow>, val covered: Set<String>)

    /**
     * The snippet rows to offer beside a language server's words, for the prefix the user has typed.
     *
     * [serverWords] is what the server returned, in its own order. A word that is exactly a snippet prefix
     * is dropped from the server list and offered once, as the snippet: two rows with the same text would
     * make the popup ambiguous, and the wrong pick inserts a body with no tab stops. Snippets come first
     * because a short prefix typed in full is a deliberate request for that snippet, and the rows are
     * capped after the merge so a server that returns 200 words cannot hide them.
     */
    fun publishPlan(prefix: String, language: String, serverWords: List<String>, max: Int = 50): PublishPlan {
        val pack = Snippets.forLanguage(language)
        val rows = matchRows(prefix, pack)
            .take(max)
            .map { SnippetRow(it.prefix, it.name, it.body, plainBody(it.body), isSnippet = true) }
        // A WORD THE PACK ALSO HAS IS THE CALLER'S TO DROP, because the caller already holds it and a popup that lists
        // the same text twice makes the second pick insert a body with no tab stops. The snippet wins.
        val words = serverWords.filter { it.isNotEmpty() && it.startsWith(prefix, ignoreCase = true) }
        val snippetPrefixes = rows.map { it.label }.toSet()
        return PublishPlan(rows, words.filter { it in snippetPrefixes }.toSet())
    }

    /** The snippet rows alone, for a caller that does not need the covered-word set. */
    fun completionRows(prefix: String, language: String, serverWords: List<String>, max: Int = 50): List<SnippetRow> =
        publishPlan(prefix, language, serverWords, max).rows

    /**
     * The pack's rows for [prefix], filtered by ONE rule and ordered so the case-exact match still wins.
     *
     * THE POPUP HAD TWO IDEAS OF WHAT A PREFIX MEANS. The snippet rows were matched case-SENSITIVELY while the server's
     * words beside them were matched with `startsWith(prefix, ignoreCase = true)` (publishPlan, below), so typing DEF in
     * a python or kotlin file offered identifiers and no snippet, while def offered both. A popup is a suggestion list
     * and not a search: someone typing DEF wants def.
     *
     * THE CASE-EXACT MATCH IS RANKED FIRST, and that ordering is what makes the ignoreCase safe rather than lossy -
     * without it, making the match case-insensitive turns a precise match into one of several. The rest of the order is
     * unchanged (shortest prefix, then alphabetical), so two runs over the same pack agree, and an empty prefix keeps
     * every row with its old order.
     */
    internal fun matchRows(prefix: String, pack: List<Snippet>): List<Snippet> {
        // A SKIPPED LETTER IS NOT A MISSING SNIPPET. This matched on `startsWith` alone, so `fn` found nothing in a pack
        // that holds `fun` - measured against the kotlin pack, whose labels are fun, class, dclass, object, interface,
        // when, if, for, try, main, val and pkg: `fn` returned [], `fu` returned [fun]. A phone keyboard skips letters,
        // and a snippet that disappears because of one is worse than a word that does, because the word can still be
        // typed out.
        //
        // PREFIX MATCHES LEAD, and that is not a taste question: a snippet row INSERTS text, so a subsequence hit that
        // outranked a prefix hit would insert the wrong body. One character is exempt from the subsequence tier, because
        // one character matches most of any pack - the remote path draws the same line at two.
        val lower = prefix.lowercase()
        fun subseqOnly(p: String): Boolean =
            prefix.length >= 2 && !p.startsWith(prefix, ignoreCase = true) &&
                FuzzyCompletionRank.window(lower, p.lowercase()) != null
        return pack.filter { it.prefix.isNotEmpty() && (it.prefix.startsWith(prefix, ignoreCase = true) || subseqOnly(it.prefix)) }
            .sortedWith(compareBy(
                { if (it.prefix.startsWith(prefix, ignoreCase = true)) 0 else 1 },
                { if (it.prefix.startsWith(prefix)) 0 else 1 },
                { it.prefix.length },
                { it.prefix },
            ))
    }

    /**
     * The text a snippet body inserts when nothing can start a tab-stop session: placeholders become their
     * defaults, choices become their first choice, and bare stops disappear. A popup row that inserted the
     * raw body would put `${1:name}` in the user's file.
     */
    fun plainBody(body: String): String {
        var out = body
        // A LONE `}` IS A SYNTAX ERROR ON ANDROID AND NOT ON THE JVM, which is why the unit tests here were green while the
        // whole snippet path threw on the device. java.util.regex is backed by ICU on Android, and ICU's parser rejects a
        // closing brace that closes no quantifier where OpenJDK reads it as a literal. Build 2084 logged
        // `snippets=plan-failed:PatternSyntaxException message='Syntax error in regexp pattern near index 24` - index 24
        // is the end of the 24-character `choice` pattern below, and the throw happened before any row was built, so no
        // snippet reached the popup in any language and jedi's words were published undeduplicated.
        //
        // ALL THREE, NOT THE ONE THAT THREW. Only the first Regex() is ever reached, so fixing `choice` alone would have
        // moved the same exception one line down to `def` and then to `bare`, and a device run between the two would have
        // looked like a fix. Every brace that closes a ${...} is escaped; the patterns are otherwise unchanged and the
        // bodies in SnippetEngineTest give the same output either way on the JVM.
        val choice = Regex("\\$\\{\\d+\\|([^,}|]*)[^}]*\\}")
        val def = Regex("\\$\\{\\d+:([^{}]*(?:\\{[^{}]*\\}[^{}]*)*)\\}")
        val bare = Regex("\\$\\{\\d+\\}")
        val numbered = Regex("\\$\\d+")
        var prev: String
        do {
            prev = out
            out = out.replace(choice, "$1").replace(def, "$1").replace(bare, "").replace(numbered, "")
        } while (out != prev)
        return out
    }

    /** Prefix candidates for completion popups. */
    fun suggest(prefix: String, language: String, extra: List<Snippet> = emptyList()): List<Snippet> =
        (extra + Snippets.forLanguage(language)).filter { it.prefix.startsWith(prefix) }
}

/** Tab / shift-tab navigation over an [InsertResult.stops] list. Call [onEdit] as the user types. */
class SnippetSession(stops: List<TabStop>) {
    private var all = stops.toMutableList()
    private val order: List<Int> get() = all.map { it.index }.distinct()
        .sortedBy { if (it == 0) Int.MAX_VALUE else it }
    private var pos = -1
    var finished = false
        private set

    private fun range(idx: Int): TabRange {
        val g = all.filter { it.index == idx }
        val p = g.first()
        return TabRange(idx, p.start, p.end, g.drop(1).map { it.start..it.end }, p.choices)
    }

    fun current(): TabRange? = if (pos in order.indices) range(order[pos]) else null

    /**
     * The next (or previous) choice of the stop the caret is on, or null when this stop has none.
     *
     * [shown] is the text the buffer holds for the stop, because the session tracks ranges and not text: the placeholder
     * inserts its first choice, so "which one is showing" is a question only the buffer can answer. The stops after this
     * one are shifted by the length change here, so the Tab that follows still selects the right text - a swap that left
     * them where they were would make every later placeholder select its neighbour.
     */
    /**
     * The mirrors of the stop the caret is on, filled with [shown] - the text the buffer holds for that stop.
     *
     * `TabRange.mirrors` has been computed on every range() call and read by nobody, so a snippet that repeats a
     * placeholder (\`${1:name} = ${1:name}\`) left the second copy as the default however the first was edited. The
     * swaps come back HIGHEST OFFSET FIRST so a caller can apply them in order without moving the ones it has not
     * reached, and each one is applied to this session's own ranges as it is handed out.
     */
    fun mirrorSwaps(shown: String): List<ChoiceSwap> {
        val r = current() ?: return emptyList()
        val out = ArrayList<ChoiceSwap>()
        for (m in r.mirrors.sortedByDescending { it.first }) {
            val len = m.last - m.first + 1
            if (shown.length == len) continue          // already what the buffer holds
            onEdit(m.first, len, shown.length)
            out.add(ChoiceSwap(m.first, m.first + shown.length, shown))
        }
        return out
    }

    fun cycleChoice(shown: String, dir: Int = 1): ChoiceSwap? {
        val r = current() ?: return null
        if (r.choices.isEmpty()) return null
        val n = r.choices.size
        val at = r.choices.indexOfFirst { it == shown }
        val next = if (at < 0) r.choices[0] else r.choices[((at + dir) % n + n) % n]
        if (next == shown) return null
        onEdit(r.start, shown.length, next.length)
        return ChoiceSwap(r.start, r.start + next.length, next)
    }

    fun next(): TabRange? {
        val o = order
        if (pos + 1 >= o.size) { finished = true; return null }
        pos++
        val r = range(o[pos])
        if (r.index == 0) finished = true
        return r
    }

    fun prev(): TabRange? {
        if (pos <= 0) return current()
        pos--
        finished = false
        return range(order[pos])
    }

    /** Shift stops after a text edit: [offset] replaced [deleted] chars with [inserted] chars. */
    fun onEdit(offset: Int, deleted: Int, inserted: Int) {
        val delta = inserted - deleted
        val endDel = offset + deleted
        all = all.map { t ->
            fun mv(p: Int, isEnd: Boolean): Int = when {
                p < offset -> p
                p >= endDel && !(isEnd && p == offset && deleted == 0 && false) -> p + delta
                else -> offset + inserted // inside deleted region
            }
            val s = if (t.start == offset && deleted == 0) t.start else mv(t.start, false)
            val e = if (t.end == offset && deleted == 0) t.end + inserted else mv(t.end, true)
            t.copy(start = s, end = maxOf(s, e))
        }.toMutableList()
    }
}

object Snippets {
    private fun s(prefix: String, name: String, vararg body: String) =
        Snippet(prefix, name, body.joinToString("\n"), name)

    val python: List<Snippet> = listOf(
        s("def", "function", "def \${1:name}(\${2:args}):", "\t\${3:\"\"\"\${4:doc}\"\"\"}", "\t\${0:pass}"),
        s("class", "class", "class \${1:Name}\${2:(\${3:object})}:", "\tdef __init__(self\${4:, args}):", "\t\t\${0:pass}"),
        s("ifmain", "if __name__ == '__main__'", "if __name__ == \"__main__\":", "\t\${0:main()}"),
        s("for", "for loop", "for \${1:item} in \${2:items}:", "\t\${0:pass}"),
        s("try", "try/except", "try:", "\t\${1:pass}", "except \${2:Exception} as \${3:e}:", "\t\${0:raise}"),
        s("with", "with", "with \${1:open(\${2:path})} as \${3:f}:", "\t\${0:pass}"),
        s("import", "import", "import \${1:module}"),
        s("from", "from import", "from \${1:module} import \${0:name}"),
        s("if", "if", "if \${1:cond}:", "\t\${0:pass}"),
        s("while", "while", "while \${1:cond}:", "\t\${0:pass}"),
        s("lambda", "lambda", "lambda \${1:x}: \${0:x}"),
        s("main", "main function", "def main():", "\t\${0:pass}", "", "", "if __name__ == \"__main__\":", "\tmain()")
    )

    val kotlin: List<Snippet> = listOf(
        s("fun", "function", "fun \${1:name}(\${2:args}): \${3:Unit} {", "\t\$0", "}"),
        s("class", "class", "class \${1:Name}(\${2}) {", "\t\$0", "}"),
        s("dclass", "data class", "data class \${1:Name}(val \${2:id}: \${3:Int})"),
        s("object", "object", "object \${1:Name} {", "\t\$0", "}"),
        s("interface", "interface", "interface \${1:Name} {", "\t\$0", "}"),
        s("when", "when", "when (\${1:x}) {", "\t\${2:1} -> \${3:TODO()}", "\telse -> \$0", "}"),
        s("if", "if", "if (\${1:cond}) {", "\t\$0", "}"),
        s("for", "for loop", "for (\${1:i} in \${2:0 until n}) {", "\t\$0", "}"),
        s("try", "try/catch", "try {", "\t\${1}", "} catch (e: \${2:Exception}) {", "\t\$0", "}"),
        s("main", "main", "fun main() {", "\t\$0", "}"),
        s("val", "val", "val \${1:name}\${2:: \${3:Type}} = \$0"),
        s("pkg", "package", "package \${1:com.example}")
    )

    val javascript: List<Snippet> = listOf(
        s("fn", "function", "function \${1:name}(\${2:args}) {", "\t\$0", "}"),
        s("afn", "async function", "async function \${1:name}(\${2:args}) {", "\t\$0", "}"),
        s("arrow", "arrow function", "const \${1:name} = (\${2:args}) => {", "\t\$0", "};"),
        s("class", "class", "class \${1:Name} {", "\tconstructor(\${2:args}) {", "\t\t\$0", "\t}", "}"),
        s("for", "for loop", "for (let \${1:i} = 0; \$1 < \${2:arr}.length; \$1++) {", "\t\$0", "}"),
        s("forof", "for of", "for (const \${1:item} of \${2:items}) {", "\t\$0", "}"),
        s("if", "if", "if (\${1:cond}) {", "\t\$0", "}"),
        s("try", "try/catch", "try {", "\t\${1}", "} catch (\${2:err}) {", "\t\$0", "}"),
        s("log", "console.log", "console.log(\${1:value});\$0"),
        s("import", "import", "import \${2:name} from '\${1:module}';"),
        s("imp", "import named", "import { \${2:name} } from '\${1:module}';"),
        s("then", "promise then", "\${1:promise}.then((\${2:res}) => {", "\t\$0", "});")
    )


    val shell: List<Snippet> = listOf(
        s("sh", "shebang", "#!/bin/sh"),
        s("if", "if", "if [ \${1:-n} \${2:-\"\$x\"} ]; then", "\t\${0::}", "fi"),
        s("for", "for loop", "for \${1:i} in \${2:\"\$@\"}; do", "\t\${0::}", "done"),
        s("while", "while loop", "while \${1:read -r line}; do", "\t\${0::}", "done"),
        s("case", "case", "case \${1:\"\$x\"} in", "\t\${2:pattern}) \${0::} ;;", "esac"),
        s("fn", "function", "\${1:name}() {", "\t\${0::}", "}")
    )

    val sql: List<Snippet> = listOf(
        s("select", "select", "SELECT \${1:*} FROM \${2:table} WHERE \${0:1=1};"),
        s("insert", "insert", "INSERT INTO \${1:table} (\${2:cols}) VALUES (\${0:vals});"),
        s("update", "update", "UPDATE \${1:table} SET \${2:col} = \${0:value} WHERE \${3:1=1};"),
        s("create", "create table", "CREATE TABLE \${1:name} (", "\t\${2:id} \${3:INTEGER} PRIMARY KEY,\$0", ");"),
        s("join", "join", "JOIN \${1:other} ON \${2:a.id} = \${0:b.a_id}")
    )

    val go: List<Snippet> = listOf(
        s("func", "function", "func \${1:name}(\${2}) \${3:error} {", "\t\$0", "}"),
        s("iferr", "if err != nil", "if err != nil {", "\treturn \${0:err}", "}"),
        s("for", "for loop", "for \${1:i} := 0; \$1 < \${2:n}; \$1++ {", "\t\$0", "}"),
        s("struct", "struct", "type \${1:Name} struct {", "\t\${2:Field} \${3:string}\$0", "}"),
        s("main", "main", "func main() {", "\t\$0", "}"),
        s("test", "table test", "func Test\${1:Name}(t *testing.T) {", "\t\$0", "}")
    )

    val rust: List<Snippet> = listOf(
        s("fn", "function", "fn \${1:name}(\${2}) \${3:-> ()} {", "\t\$0", "}"),
        s("impl", "impl", "impl \${1:Type} {", "\t\${0:fn new() -> Self { todo!() }}", "}"),
        s("match", "match", "match \${1:value} {", "\t\${2:pattern} => \${0:todo!()},", "}"),
        s("struct", "struct", "struct \${1:Name} {", "\t\${2:field}: \${3:String},\$0", "}"),
        s("for", "for loop", "for \${1:item} in \${2:items} {", "\t\$0", "}"),
        s("test", "test", "#[test]", "fn \${1:name}() {", "\t\$0", "}")
    )

    val java: List<Snippet> = listOf(
        s("class", "class", "public class \${1:Name} {", "\t\$0", "}"),
        s("main", "main", "public static void main(String[] args) {", "\t\$0", "}"),
        s("for", "for loop", "for (int \${1:i} = 0; \$1 < \${2:n}; \$1++) {", "\t\$0", "}"),
        s("try", "try/catch", "try {", "\t\${1}", "} catch (\${2:Exception} \${3:e}) {", "\t\$0", "}"),
        s("sout", "System.out.println", "System.out.println(\${1:value});\$0")
    )

    val c: List<Snippet> = listOf(
        s("main", "main", "int main(int argc, char **argv) {", "\t\$0", "\treturn 0;", "}"),
        s("for", "for loop", "for (int \${1:i} = 0; \$1 < \${2:n}; \$1++) {", "\t\$0", "}"),
        s("if", "if", "if (\${1:cond}) {", "\t\$0", "}"),
        s("struct", "struct", "struct \${1:Name} {", "\t\${2:int} \${3:field};\$0", "};"),
        s("inc", "include", "#include <\${1:stdio.h}>\$0")
    )

    val dockerfile: List<Snippet> = listOf(
        s("from", "FROM", "FROM \${1:image}:\${2:tag}"),
        s("run", "RUN", "RUN \${1:command}"),
        s("copy", "COPY", "COPY \${1:src} \${2:dest}"),
        s("workdir", "WORKDIR", "WORKDIR \${1:/app}"),
        s("entry", "ENTRYPOINT", "ENTRYPOINT [\"\${1:binary}\"]\$0")
    )

    val yaml: List<Snippet> = listOf(
        s("kv", "key: value", "\${1:key}: \${2:value}"),
        s("list", "key with a list", "\${1:key}:", "  - \${2:item}"),
        s("map", "key with a nested map", "\${1:key}:", "  \${2:child}: \${3:value}"),
        s("block", "literal block", "\${1:key}: |", "  \${2:text}"),
        s("anchor", "anchored map", "\${1:name}: &\${2:anchor}", "  \${3:key}: \${4:value}")
    )

    val toml: List<Snippet> = listOf(
        s("table", "[table]", "[\${1:table}]"),
        s("kv", "key = value", "\${1:key} = \"\${2:value}\""),
        s("arr", "key = [..]", "\${1:key} = [\${2:value}]"),
        s("itable", "[[array of tables]]", "[[\${1:table}]]"),
        s("dotted", "dotted key", "\${1:a}.\${2:b} = \${3:value}")
    )

    val json: List<Snippet> = listOf(
        s("obj", "object", "{", "  \"\${1:key}\": \${2:value}", "}"),
        s("arr", "array", "[", "  \${1:value}", "]"),
        s("kv", "key: value", "\"\${1:key}\": \${2:value}"),
        s("nil", "key: null", "\"\${1:key}\": null")
    )

    /**
     * RUBY, HTML, CSS AND XML HAD A GRAMMAR, A NAME ON THE STATUS LINE AND NO PACK. `canonicalLanguage` passed anything
     * it did not recognise straight through, so "rb" reached a `when` with no branch and got an empty list: a person in a
     * .rb file got a completion popup with nothing in it while a person in a .py file got twelve entries, and nothing in
     * the app said that was deliberate. The packs are the same shape as the rest: the constructs a file of that language
     * actually starts with, each with the stop the caret should land on.
     */
    val ruby: List<Snippet> = listOf(
        s("def", "method", "def \${1:name}(\${2})", "\t\$0", "end"),
        s("class", "class", "class \${1:Name}", "\t\$0", "end"),
        s("mod", "module", "module \${1:Name}", "\t\$0", "end"),
        s("each", "each block", "\${1:items}.each do |\${2:item}|", "\t\$0", "end"),
        s("do", "block", "do |\${1:x}|", "\t\$0", "end"),
        s("req", "require", "require '\${1:lib}'\$0")
    )

    /**
     * GROOVY, WHICH IS WHAT A build.gradle FILE IS, and the pack is five lines because that is what repeats in a build
     * file: a dependency coordinate and a plugin id are written ten times each, and the blocks that hold them are
     * written once.
     *
     * WHAT IS NOT HERE, ON PURPOSE. `plugins { }`, `dependencies { }` and `android { }` are templates, not snippets: a
     * popup that offers a block the user writes once per file is noise in front of the names they are typing, and the
     * test below fails if one of them is ever added.
     */
    val groovy: List<Snippet> = listOf(
        s("impl", "implementation dependency", "implementation '\${1:group}:\${2:artifact}:\${3:version}'\$0"),
        s("testImpl", "test implementation", "testImplementation '\${1:group}:\${2:artifact}:\${3:version}'\$0"),
        s("androidTestImpl", "android test implementation", "androidTestImplementation '\${1:group}:\${2:artifact}:\${3:version}'\$0"),
        s("kapt", "kapt dependency", "kapt '\${1:group}:\${2:artifact}:\${3:version}'\$0"),
        s("id", "plugin id", "id '\${1:com.android.application}'\$0"),
        // A PROJECT DEPENDENCY IS THE SAME COORDINATE LINE IN A DIFFERENT SHAPE, and a multi-module build repeats it as
        // often as any other: `implementation project(':core')` is what a reader types when the dependency is a module.
        s("proj", "project dependency", "implementation project('\${1::core}')"),
    )

    /**
     * PHP: the definitions and the loops that are written over and over. `<?php` is first because every .php file starts
     * with it, and `?->` is the nullsafe call a reader reaches for on a nullable object.
     */
    /**
     * LUA IS THE LAST LANGUAGE WITH A KEYWORD TABLE AND NO PACK. Syntax maps .lua to the grammar, CommentSyntax answers
     * "-- ", KeywordTable has LUA and ScopedWords walks its blocks, so a .lua file has colours, a comment chord and a
     * scoped word list - and a popup with no snippet rows in it, while every other language with a keyword table has a
     * pack. The rows below are the shapes a Lua file repeats: a numeric and a generic for, a named and a local
     * function, a while, an if, a local and the require line. `if` is here although KeywordTable also publishes it,
     * because publishPlan already drops a server word the pack carries (the snippet wins), so the row costs no
     * duplicate and the pack stays the same shape as its siblings.
     */
    val lua: List<Snippet> = listOf(
        s("for", "numeric for", "for \${1:i} = 1, \${2:n} do", "\t\$0", "end"),
        s("forin", "generic for", "for \${1:k}, \${2:v} in pairs(\${3:t}) do", "\t\$0", "end"),
        s("fn", "function", "function \${1:name}(\${2:args})", "\t\$0", "end"),
        s("lfn", "local function", "local function \${1:name}(\${2:args})", "\t\$0", "end"),
        s("while", "while loop", "while \${1:cond} do", "\t\$0", "end"),
        s("if", "if", "if \${1:cond} then", "\t\$0", "end"),
        s("local", "local", "local \${1:name} = \${0:value}"),
        s("req", "require", "local \${1:m} = require('\${2:module}')"),
    )

    val php: List<Snippet> = listOf(
        s("php", "php open tag", "<?php", "\$0"),
        s("fn", "function", "function \${1:name}(\${2:\$arg}) {", "	\$0", "}"),
        s("pubfn", "public typed function", "public function \${1:name}(\${2}): \${3:string} {", "	\$0", "}"),
        s("foreach", "foreach", "foreach (\${1:\$items} as \${2:\$key} => \${3:\$value}) {", "	\$0", "}"),
        s("try", "try/catch", "try {", "	\$0", "} catch (\${1:Exception} \${2:\$e}) {", "	throw \${2:\$e};", "}"),
        s("nullsafe", "nullsafe call", "\${1:\$object}?->\${2:method}(\${3})\$0"),
    )

    val html: List<Snippet> = listOf(
        s("html5", "HTML5 skeleton", "<!DOCTYPE html>", "<html lang=\"\${1:en}\">", "<head>", "\t<meta charset=\"utf-8\">", "\t<title>\${2:Title}</title>", "</head>", "<body>", "\t\$0", "</body>", "</html>"),
        s("a", "link", "<a href=\"\${1:url}\">\${2:text}</a>\$0"),
        s("img", "image", "<img src=\"\${1:src}\" alt=\"\${2:alt}\">\$0"),
        s("div", "div", "<div class=\"\${1:name}\">", "\t\$0", "</div>"),
        s("ul", "list", "<ul>", "\t<li>\${1:item}</li>", "\t\$0", "</ul>"),
        s("input", "input", "<input type=\"\${1:text}\" name=\"\${2:name}\">\$0")
    )

    val css: List<Snippet> = listOf(
        s("rule", "rule", "\${1:selector} {", "\t\${2:property}: \${3:value};", "}"),
        s("flex", "flex container", "display: flex;", "align-items: \${1:center};", "gap: \${2:8px};\$0"),
        s("grid", "grid", "display: grid;", "grid-template-columns: \${1:repeat(2, 1fr)};", "gap: \${2:8px};\$0"),
        s("media", "media query", "@media (\${1:max-width}: \${2:600px}) {", "\t\$0", "}"),
        s("var", "custom property", "--\${1:name}: \${2:value};\$0")
    )

    val xml: List<Snippet> = listOf(
        s("decl", "XML declaration", "<?xml version=\"1.0\" encoding=\"\${1:UTF-8}\"?>"),
        s("el", "element", "<\${1:tag}>\${2}</\${1:tag}>\$0"),
        s("attr", "element with an attribute", "<\${1:tag} \${2:name}=\"\${3:value}\">\${4}</\${1:tag}>\$0"),
        s("cdata", "CDATA", "<![CDATA[\${1:text}]]>\$0"),
        s("ns", "namespace", "xmlns:\${1:prefix}=\"\${2:uri}\"\$0")
    )

    /**
     * THE LANGUAGE A PACK IS KEYED BY, FOR A FILE NAME, AN EXTENSION OR A SCOPE.
     *
     * EVERY ALIAS THE GRAMMAR TABLE CAN PRODUCE IS HERE, and that is the point: the entries this function does not
     * recognise are passed through unchanged, so an extension the editor colours but this list forgot resolves to a
     * language with no pack - which is silent, because the popup simply opens empty. The list was missing .pyi/.pxd/.pyx
     * (Python), .mts/.cts (TypeScript), .c++/.hh/.hxx/.h++/.ino (C++), .htm, .svg, .ini/.cfg/.conf/.service and .env, on
     * top of the four languages that had no pack at all. `everyLanguageTheEditorCanReportReachesAPackOrIsNamedAsHavingNone`
     * walks Syntax.scopes() and fails if a new extension ever arrives without a pack, so this cannot silently fall behind
     * the grammar table again.
     */
    fun canonicalLanguage(lang: String): String {
        // NO ALIAS TABLE, AND THAT IS THE POINT. Every caller in the product hands this function a name that
        // languageForScope already returned, and all 22 values LANGUAGE_BY_SCOPE can return are canonical - so the
        // forty extension aliases this used to carry ("pyw", "kts", "mjs", "cpp", "gradle", "scss", ...) were
        // unreachable from any path the product takes, and only tests that passed a file name ever arrived here.
        // They are deleted rather than kept and tested: a table entry nothing reaches is the same problem as a row
        // nothing runs, and the comment that said jedi and tsserver passed bare ids was what made the dead table look
        // alive - both of them call languageForFile with a path. What is left is the normalising this function still
        // owes its callers: lowercase, a leading dot stripped, the last dotted segment, so a scope ("source.lua") and a
        // name ("notes.lua") answer the same thing.
        return lang.lowercase().trimStart('.').substringAfterLast('.')
    }

    /**
     * EVERY PACK, BY THE LANGUAGE ID [forLanguage] ANSWERS FOR, AND THE ONLY PLACE THE SET IS WRITTEN DOWN.
     *
     * This was a `when` with one branch per language, and the cost was not in the lookup: it was that nothing could
     * enumerate the packs, so the test that holds the invariants every pack owes carried its own hand-copied list of
     * fourteen. A hand-copied population is the same defect as a stale list - it omits what it was not updated for
     * (python, kotlin, javascript, groovy and php were all missing, so five packs were unguarded) and it can only
     * confirm that the copy agrees with itself. The map is that enumeration: a pack in here is reachable and checked,
     * and a pack added in six months needs no second edit anywhere.
     *
     * A LANGUAGE WITH NO PACK IS STILL ABSENT FROM THIS MAP ON PURPOSE, and its absence is a decision recorded in
     * SnippetEngineTest's no-pack set with a reason. Empty is the honest answer for a format whose structure is one
     * line - markdown, makefile, ignore - and a guessed pack is worse than an empty popup.
     */
    /**
     * THE FOUR CODE LANGUAGES THE SIX GRAMMARS BROUGHT IN, and every snippet is a construct whose words are already in
     * that language's keyword table - nothing here invents syntax the table does not have. A C# file could be opened,
     * coloured, commented, indented and completed and still had no way to type `class` and get a body: the popup offered
     * keywords, which is a word, not a shape.
     *
     * A LITERAL DOLLAR GOES INSIDE A TAB STOP'S DEFAULT, the way the shell pack writes `$x`, because a bare `$` in the
     * snippet text is the parser's own syntax. That is why PowerShell's variables read `${1:$item}`.
     *
     * AND EVERY ONE OF THOSE DOLLARS IS ESCAPED FOR KOTLIN AS WELL, which is the trap this pack walked into first: the
     * text has to survive TWO languages. `\${1:$item}` does not compile here - Kotlin reads `$item` as a template and
     * fails with "Unresolved reference 'item'" - so the literal is written `\${1:\$item}`. No JUnit test can catch that
     * class of mistake, because the source has to compile before any test in it can run; the build is the guard, and
     * this note is what the next pack with a dollar in it needs.
     */
    val csharp: List<Snippet> = listOf(
        s("class", "class", "class \${1:Name}", "{", "    \${0::}", "}"),
        s("iface", "interface", "interface \${1:Name}", "{", "    \${0::}", "}"),
        s("ns", "namespace", "namespace \${1:Name}", "{", "    \${0::}", "}"),
        s("prop", "property", "public \${1:string} \${2:Name} { get; set; }"),
        s("foreach", "foreach", "foreach (var \${1:item} in \${2:items})", "{", "    \${0::}", "}")
    )

    val swift: List<Snippet> = listOf(
        s("func", "function", "func \${1:name}(\${2}) -> \${3:Void} {", "    \${0::}", "}"),
        s("struct", "struct", "struct \${1:Name} {", "    \${0::}", "}"),
        s("protocol", "protocol", "protocol \${1:Name} {", "    \${0::}", "}"),
        s("guard", "guard", "guard \${1:condition} else {", "    \${0::}", "}"),
        s("enum", "enum", "enum \${1:Name} {", "    case \${2:value}", "}")
    )

    val dart: List<Snippet> = listOf(
        s("class", "class", "class \${1:Name} {", "  \${0::}", "}"),
        s("mixin", "mixin", "mixin \${1:Name} {", "  \${0::}", "}"),
        s("import", "import", "import '\${1:package}';"),
        s("for", "for loop", "for (var \${1:i} = 0; \${1:i} < \${2:n}; \${1:i}++) {", "  \${0::}", "}"),
        s("switch", "switch", "switch (\${1:value}) {", "  case \${2:x}:", "    \${0::}", "}")
    )

    val powershell: List<Snippet> = listOf(
        s("func", "function", "function \${1:Name} {", "    param(\${2})", "    \${0::}", "}"),
        s("foreach", "foreach", "foreach (\${1:\$item} in \${2:\$collection}) {", "    \${0::}", "}"),
        s("if", "if", "if (\${1:\$condition}) {", "    \${0::}", "}"),
        s("try", "try/catch", "try {", "    \${0::}", "} catch {", "    \${1:\$_.Exception.Message}", "}"),
        s("param", "param block", "param(", "    [\${1:string}]\${2:\$Name}", ")")
    )

    val all: Map<String, List<Snippet>> = mapOf(
        "python" to python, "kotlin" to kotlin, "javascript" to javascript, "shell" to shell,
        "sql" to sql, "go" to go, "rust" to rust, "java" to java, "c" to c, "dockerfile" to dockerfile,
        "yaml" to yaml, "toml" to toml, "json" to json, "ruby" to ruby, "lua" to lua,
        "groovy" to groovy, "php" to php, "html" to html, "css" to css, "xml" to xml,
        "csharp" to csharp, "swift" to swift, "dart" to dart, "powershell" to powershell,
    )

    fun forLanguage(lang: String): List<Snippet> = all[canonicalLanguage(lang)] ?: emptyList()

    /**
     * THE PACK FOLLOWS THE SCOPE THE EDITOR COLOURS THE FILE WITH, not a second extension table.
     *
     * languageForFile used to hand the extension to [canonicalLanguage], which was a third table of extensions beside
     * Syntax's two, and the two disagreed where it mattered: a Gemfile, Rakefile, Podfile, Vagrantfile, Brewfile,
     * Guardfile, Capfile, Fastfile or Appraisals is Ruby by NAME, and `.gitconfig` and `.editorconfig` are TOML by
     * name - the editor coloured every one of them and the popup in them was empty, because "gemfile" is not an
     * extension canonicalLanguage has a line for. The scope is the thing the app already computed to colour the file,
     * so it is the thing that decides the pack.
     *
     * An empty answer means "no pack for this scope" and is only ever a decision when a test names it: the coverage
     * test walks every extension and every recognised name and requires each to reach a pack or be on its no-pack list.
     */
    private val LANGUAGE_BY_SCOPE: Map<String, String> = mapOf(
        "source.python" to "python",
        "source.kotlin" to "kotlin",
        "source.java" to "java",
        "source.js" to "javascript",
        "source.js.jsx" to "javascript",
        "source.ts" to "javascript",
        "source.tsx" to "javascript",
        "source.c" to "c",
        "source.cpp" to "c",
        "source.go" to "go",
        "source.rust" to "rust",
        "source.groovy" to "groovy",
        "source.php" to "php",
        "source.css" to "css",
        "source.css.scss" to "css",
        "source.css.less" to "css",
        "source.json" to "json",
        "source.json.comments" to "json",
        "source.yaml" to "yaml",
        "source.toml" to "toml",
        "source.sql" to "sql",
        "source.dockerfile" to "dockerfile",
        "source.shell" to "shell",
        "source.ruby" to "ruby",
        "source.lua" to "lua",
        "source.makefile" to "makefile",
        // THE SIX GRAMMARS THAT BECAME REACHABLE WITH THEIR EXTENSIONS. Each one names a language id with no pack
        // behind it, so a .cs file asks for csharp and gets an empty list - which is the honest answer and is recorded
        // in SnippetEngineTest's no-pack list rather than left as an empty popup nobody decided about.
        "source.diff" to "diff", "source.dart" to "dart", "source.powershell" to "powershell",
        "source.cs" to "csharp", "source.swift" to "swift", "text.tex.latex" to "latex",
        "source.ignore" to "ignore",
        "text.html.basic" to "html",
        "text.xml" to "xml",
        "text.html.markdown" to "markdown",
    )

    /** The pack's language for a scope the editor produced, or "" when the scope has none. */
    fun languageForScope(scope: String?): String = LANGUAGE_BY_SCOPE[scope] ?: ""

    fun languageForFile(name: String): String = languageForScope(Syntax.scopeFor(name.substringAfterLast('/')))
}
