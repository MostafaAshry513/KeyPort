package app.keyport.ide

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener

/**
 * One diagnostic: a squiggle in the editor / a row in the problems list.
 *
 * [line] is 0-based, [col] is 0-based, [severity] is 1 = error, 2 = warning.
 */
data class Diag(
    val line: Int,
    val col: Int,
    val severity: Int,
    val message: String,
    /** Who produced it, when that is known: "pyflakes", "pycodestyle", the app's own bracket check. */
    val source: String? = null,
    /** The producer's own code, e.g. pycodestyle's E999 for a file it could not parse. */
    val code: String? = null,
    /** "parse" when the checker could not parse the file at all, so nothing in it can be resolved. */
    val kind: String? = null,
)

/**
 * Synchronous diagnostics for the editor.
 *
 * The owner calls [check] off the main thread (blocking). Python goes through
 * lint.py (pyflakes) via Chaquopy on-device; on desktop tests inject
 * [pythonRunner]. JSON is checked with org.json parse errors; a handful of
 * other languages get cheap bracket-balance checks.
 */
object Diagnostics {

    /**
     * Runs Python source through a checker and returns lint.py's JSON output
     * (a string containing a JSON array of {line, col, severity, message}).
     *
     * Android wiring: assign [chaquopyRunner] once (after Chaquopy is started).
     * Desktop tests assign a runner that shells out to `python3 lint.py`.
     * If no runner is installed, Python sources return no diagnostics.
     */
    @Volatile
    var pythonRunner: ((String) -> String)? = null

    /** Lint runner backed by Chaquopy's embedded Python. Call after Python.start(). */
    fun chaquopyRunner(): (String) -> String {
        val pyClass = Class.forName("com.chaquo.python.Python")
        val py = pyClass.getMethod("getInstance").invoke(null)
        val module = pyClass.getMethod("getModule", String::class.java).invoke(py, "lint")
        val callAttr = module.javaClass.getMethod(
            "callAttr", String::class.java, Array<Any>::class.java
        )
        return { source ->
            val result = callAttr.invoke(module, "lint_json", arrayOf<Any>(source))
            result.toString()
        }
    }

    /**
     * [scope] is Doc.scope, which is a TextMate scope ("source.json"), or a bare language id or file extension in
     * tests ("json", "py", "kt"). It used to be read as a bare id only, so every real file arrived as "source.json",
     * matched nothing and fell through to emptyList(): Python, JSON and bracket diagnostics never ran in the app.
     * The id is resolved through [Syntax.langIdFor], which is derived from the same map that produces the scopes.
     */
    fun check(text: String, scope: String?): List<Diag> = when (checkerFor(scope)) {
        "python" -> checkPython(text)
        "json" -> checkJson(text)
        "jsonc" -> checkJsonc(text)
        "yaml" -> checkYaml(text)
        "brackets" -> checkBrackets(text)
        else -> emptyList()
    }

    /**
     * Which checker a scope gets, or null when the app ships no checker for it. Pure, so the coverage test can walk
     * every scope the editor can produce through it and fail when one of them resolves to nothing in silence.
     */
    fun checkerFor(scope: String?): String? {
        val lang = Syntax.langIdFor(scope) ?: return null
        return when (lang) {
            "py", "pyw", "pyi", "python" -> "python"
            "json" -> "json"
            "jsonc" -> "jsonc"
            "yaml", "yml" -> "yaml"
            "kt", "kts", "kotlin", "java", "js", "jsx", "ts", "tsx",
            "c", "h", "cpp", "cc", "hpp", "cs", "go", "rs", "swift",
            "php", "rb", "scala", "groovy", "dart" -> "brackets"
            else -> null
        }
    }

    // ---------------------------------------------------------------- Python

    private fun checkPython(text: String): List<Diag> {
        val runner = pythonRunner ?: return emptyList()
        val raw = try {
            runner(text)
        } catch (t: Throwable) {
            return listOf(Diag(0, 0, 2, "python lint failed: ${t.message ?: t.javaClass.simpleName}"))
        }
        return parseLintJson(raw)
    }

    internal fun parseLintJson(raw: String): List<Diag> {
        val out = ArrayList<Diag>()
        val arr = try {
            JSONArray(raw)
        } catch (e: JSONException) {
            return listOf(Diag(0, 0, 2, "python lint returned bad output"))
        }
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val line = (o.optInt("line", 1) - 1).coerceAtLeast(0) // lint.py is 1-based
            val col = o.optInt("col", 0).coerceAtLeast(0)
            val sev = o.optInt("severity", 2).let { if (it == 1) 1 else 2 }
            val msg = o.optString("message", "")
            if (msg.isEmpty()) continue
            // lint.py names the parse failures it produces itself (a file that does not compile) so the caller can
            // tell "this file does not parse" from "this name is wrong" without guessing from the message text.
            val kind = o.optString("kind", "").ifEmpty { null }
            out.add(Diag(line, col, sev, msg, o.optString("source", "").ifEmpty { "pyflakes" }, o.optString("code", "").ifEmpty { null }, kind))
        }
        return out.sortedWith(compareBy({ it.line }, { it.col }))
    }

    // ------------------------------------------------------------------ JSON

    /**
     * JSON WITH COMMENTS, AND THE COMMENTS ARE THE WHOLE POINT. checkJson parses with org.json, whose tokener does not
     * skip comments, so handing it a .jsonc file would report an error on every valid commented file - a checker that
     * reds correct code, which is worse than no checker. The comments are blanked first and the rest is parsed by the
     * same code as plain JSON, so the two files agree about everything except what JSONC adds.
     *
     * NO OFFSET MAP IS NEEDED: a comment character becomes a space of the same length, so the stripped text is the same
     * length as the original and the offsets org.json reports are already the user's offsets. A newline inside a block
     * comment stays a newline, or the "[character N line M]" half of the message drifts down the file.
     *
     * AN UNCLOSED BLOCK COMMENT IS LEFT AS AN ERROR rather than quietly swallowing the rest of the file: the mask runs to
     * the end, the text it hides is blank, and the parse then fails on what remains - which is the truth about a file
     * whose closing delimiter never arrives.
     */
    internal fun checkJsonc(text: String): List<Diag> {
        if (text.isBlank()) return emptyList()
        return checkJson(BracketTools.stripComments(text))
    }

    private fun checkJson(text: String): List<Diag> {
        if (text.isBlank()) return emptyList()
        return try {
            // JSONTokener accepts both objects and arrays at the top level.
            val parsed = JSONTokener(text).nextValue()
            if (parsed !is JSONObject && parsed !is JSONArray) {
                listOf(Diag(0, 0, 1, "Top-level JSON must be an object or array"))
            } else {
                // CONTENT AFTER THE VALUE IS AN ERROR, AND nextValue() ALONE NEVER SAW IT. A tokener returns the first
                // value and stops: `{"a": 1} garbage` parsed clean and the checker said the file was fine. Whitespace
                // after the value is not content - `{"a": 1}` followed by spaces or newlines still passes - and neither
                // is a comment in a .jsonc file, because checkJsonc has already blanked those before this runs.
                val end = BracketTools.endOfTopLevelValue(text)
                val extra = if (end < 0) -1 else (end until text.length).firstOrNull { !text[it].isWhitespace() } ?: -1
                if (extra >= 0) {
                    val (line0, col) = lineColForOffset(text, extra)
                    listOf(Diag(line0, col, 1, "Content after the JSON value"))
                } else emptyList()
            }
        } catch (e: JSONException) {
            listOf(jsonErrorToDiag(e, text))
        }
    }

    /** org.json messages look like: "Expected ':' at 132 [character 133 line 5]". */
    internal fun jsonErrorToDiag(e: JSONException, text: String): Diag {
        val msg = e.message ?: "Invalid JSON"
        val m = Regex("""\[character (\d+) line (\d+)]""").find(msg)
        if (m != null) {
            val line0 = (m.groupValues[2].toIntOrNull() ?: 1) - 1
            val charAbs = m.groupValues[1].toIntOrNull() ?: 0
            val col = colForAbsoluteOffset(text, charAbs - 1, line0)
            return Diag(line0.coerceAtLeast(0), col, 1, msg.substringBefore(" [character"))
        }
        // Fallbacks: "at character N" without line info.
        val m2 = Regex("""at character (\d+)""").find(msg)
        if (m2 != null) {
            val off = (m2.groupValues[1].toIntOrNull() ?: 1) - 1
            val (line0, col) = lineColForOffset(text, off)
            return Diag(line0, col, 1, msg.substringBefore(" at character"))
        }
        return Diag(0, 0, 1, msg)
    }

    private fun lineColForOffset(text: String, offset: Int): Pair<Int, Int> {
        var line = 0
        var col = 0
        var i = 0
        val end = offset.coerceIn(0, text.length)
        while (i < end) {
            if (text[i] == '\n') { line++; col = 0 } else col++
            i++
        }
        return line to col
    }

    private fun colForAbsoluteOffset(text: String, offset: Int, expectedLine0: Int): Int {
        val (line, col) = lineColForOffset(text, offset)
        return if (line == expectedLine0) col else 0
    }

    // ------------------------------------------------------------------ YAML

    /**
     * YAML INDENTATION CANNOT CONTAIN A TAB, and nothing in the app said so: a pasted or generated .yaml file opened,
     * the grammar coloured it, and the first sign of trouble was whatever read the file later refusing it - or, worse,
     * reading a different document than the one on screen, because a tab that a tool expanded to eight columns is not
     * the indentation the file means.
     *
     * A LINE WHOSE FIRST CHARACTER IS A TAB IS AN ERROR, AND THAT IS THE WHOLE RULE. A tab is legal inside a quoted
     * scalar and inside a block scalar's content, and telling those from indentation needs the block context this
     * checker deliberately does not keep - so the finding is limited to the one case that cannot be legal: indentation
     * may not hold a tab, and a block scalar's content is indented past its key, so neither can put a tab in the first
     * column. A checker that reds a correct file is worse than no checker, which is why the ambiguous cases are left to
     * a real parser rather than guessed at here.
     */
    internal fun checkYaml(text: String): List<Diag> {
        if (text.isEmpty()) return emptyList()
        val out = ArrayList<Diag>()
        var line = 0
        var start = 0
        while (start <= text.length) {
            val nl = text.indexOf('\n', start)
            val end = if (nl < 0) text.length else nl
            if (end > start && text[start] == '\t') {
                out.add(Diag(line, 0, 1, "Tab in YAML indentation: YAML indents with spaces", "yaml", "TAB"))
            }
            if (nl < 0) break
            start = nl + 1
            line++
        }
        return out
    }

    // ------------------------------------------------------ bracket balance

    private data class Open(val ch: Char, val line: Int, val col: Int)

    /**
     * Cheap structural check: unbalanced (), [], {} outside of strings and
     * comments. Handles // line comments, slash-star block comments, and
     * '...' / "..." strings with backslash escapes. Not a parser, so it never
     * reports severity 1 for anything ambiguous; unmatched closers are errors,
     * unclosed openers at EOF are errors.
     */
    private val UNMODELED = Regex("`|\"\"\"|\\br#*\"|'[A-Za-z_]\\w*(?!\\w|')|[(,=:\\[!&|?{};]\\s*/[^/*\\s]")

    /** True when the text holds literals the bracket scanner does not model (templates, raw/text blocks, lifetimes, regex literals). */
    internal fun hasUnmodeledLiterals(text: String): Boolean = UNMODELED.containsMatchIn(text)

    /** Bracket check that never reports an error it cannot be sure of: with unmodeled literals present, findings are warnings. */
    internal fun checkBrackets(text: String): List<Diag> {
        val raw = checkBracketsRaw(text)
        if (raw.isEmpty() || !hasUnmodeledLiterals(text)) return raw
        return raw.map { it.copy(severity = 2, message = it.message + " (unverified: file has template, raw or regex literals)") }
    }

    internal fun checkBracketsRaw(text: String): List<Diag> {
        val out = ArrayList<Diag>()
        val stack = ArrayList<Open>()
        var line = 0
        var col = 0
        var i = 0
        val n = text.length

        var inLineComment = false
        var inBlockComment = false
        var inString: Char? = null // '\'' or '"'

        while (i < n) {
            val c = text[i]
            val next = if (i + 1 < n) text[i + 1] else '\u0000'

            when {
                c == '\n' -> {
                    line++; col = 0; i++
                    inLineComment = false
                    if (inString == '\'') inString = null // unterminated '...' ends at EOL in most langs
                    continue
                }
                inLineComment -> { i++; col++; continue }
                inBlockComment -> {
                    if (c == '*' && next == '/') { inBlockComment = false; i += 2; col += 2 } else { i++; col++ }
                    continue
                }
                inString != null -> {
                    if (c == '\\') { i += 2; col += 2; continue }
                    if (c == inString) inString = null
                    i++; col++; continue
                }
                c == '/' && next == '/' -> { inLineComment = true; i += 2; col += 2; continue }
                c == '/' && next == '*' -> { inBlockComment = true; i += 2; col += 2; continue }
                c == '\'' || c == '"' -> { inString = c; i++; col++; continue }
                c == '(' || c == '[' || c == '{' -> {
                    stack.add(Open(c, line, col)); i++; col++; continue
                }
                c == ')' || c == ']' || c == '}' -> {
                    val want = when (c) { ')' -> '('; ']' -> '['; else -> '{' }
                    val top = stack.lastOrNull()
                    if (top == null) {
                        out.add(Diag(line, col, 1, "Unmatched '$c'"))
                    } else if (top.ch != want) {
                        out.add(Diag(line, col, 1, "Mismatched '$c' (closes '${top.ch}' from line ${top.line + 1})"))
                        stack.removeAt(stack.size - 1)
                    } else {
                        stack.removeAt(stack.size - 1)
                    }
                    i++; col++; continue
                }
                else -> { i++; col++; continue }
            }
        }
        for (open in stack) {
            out.add(Diag(open.line, open.col, 1, "'${open.ch}' is never closed"))
        }
        return out.sortedWith(compareBy({ it.line }, { it.col }))
    }
}
