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
        "toml" -> checkToml(text)
        "markdown" -> checkMarkdown(text)
        "dockerfile" -> checkDockerfile(text)
        "xml" -> checkXml(text)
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
            "toml" -> "toml"
            "md", "markdown" -> "markdown"
            "dockerfile" -> "dockerfile"
            "xml", "svg" -> "xml"
            "kt", "kts", "kotlin", "java", "js", "jsx", "ts", "tsx",
            "c", "h", "cpp", "cc", "hpp", "cs", "go", "rs", "swift",
            "php", "rb", "scala", "groovy", "dart", "scss", "less" -> "brackets"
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

    // ------------------------------------------------------------------- XML

    /**
     * A MISMATCHED OR NEVER-CLOSED TAG IN XML, which the app shipped no checker for: text.xml covers .xml and .svg, so a
     * hand-edited config or an icon someone fixed by hand opened with the wrong nesting and said nothing. The bracket
     * checker cannot see it - tags are not brackets - and SVG files are the case where it bites, because a broken icon
     * renders as nothing at all and the file looks fine in the editor.
     *
     * XML IS STRICT, WHICH IS WHY THIS CHECK IS SOUND WHERE AN HTML ONE WOULD NOT BE: every element must be closed, names
     * are case-sensitive, and a closing tag must match the innermost open one. That is a rule about the text, not a guess
     * about intent, and it is why this is wired to text.xml only - text.html.basic is left alone, where void elements,
     * optional end tags and case-insensitive names make the same rule wrong.
     *
     * THE SHAPES THAT WOULD FOOL A SCANNER ARE READ FIRST: a comment, a CDATA section, a processing instruction and a
     * DOCTYPE (with an internal subset) are skipped whole, and a tag's own attribute values are skipped as quoted text, so
     * a `>` inside an attribute or a `<` inside CDATA is not a tag delimiter. A `<` that does not begin a name is left as
     * text: `a < b` is malformed XML too, but saying so is the parser's job, not this scan's.
     */
    internal fun checkXml(text: String): List<Diag> {
        if (text.isBlank()) return emptyList()
        val out = ArrayList<Diag>()
        val stack = ArrayList<Pair<String, Int>>()
        var line = 0
        var i = 0
        fun advance(to: Int) {
            var k = i
            while (k < to && k < text.length) { if (text[k] == '\n') line++; k++ }
            i = to
        }
        while (i < text.length) {
            if (text[i] != '<') { if (text[i] == '\n') line++; i++; continue }
            if (text.startsWith("<!--", i)) { val e = text.indexOf("-->", i + 4); if (e < 0) break; advance(e + 3); continue }
            if (text.startsWith("<![CDATA[", i)) { val e = text.indexOf("]]>", i + 9); if (e < 0) break; advance(e + 3); continue }
            if (text.startsWith("<?", i)) { val e = text.indexOf("?>", i + 2); if (e < 0) break; advance(e + 2); continue }
            if (text.startsWith("<!", i)) {
                // DOCTYPE, possibly with an internal subset: skip to the '>' that closes it, ignoring the brackets inside.
                var j = i + 2
                var depth = 0
                while (j < text.length) {
                    val c = text[j]
                    if (c == '[') depth++ else if (c == ']') depth-- else if (c == '>' && depth <= 0) break
                    j++
                }
                if (j >= text.length) break
                advance(j + 1)
                continue
            }
            val tagLine = line
            var j = i + 1
            val closing = j < text.length && text[j] == '/'
            if (closing) j++
            val nameFrom = j
            while (j < text.length && (text[j].isLetterOrDigit() || text[j] == '_' || text[j] == ':' || text[j] == '-' || text[j] == '.')) j++
            if (j == nameFrom) { line += 0; i++; continue }
            val name = text.substring(nameFrom, j)
            var q = ' '
            var selfClosing = false
            while (j < text.length) {
                val c = text[j]
                if (q != ' ') { if (c == q) q = ' '; j++; continue }
                if (c == '"' || c == '\'') { q = c; j++; continue }
                if (c == '>') { selfClosing = j > i + 1 && text[j - 1] == '/'; break }
                j++
            }
            if (j >= text.length) {
                // ONE FINDING, AT THE MISTAKE. Every tag above this one is unclosed too, but only because the file ends
                // inside this tag; naming them as well would bury the line that has to be fixed.
                out.add(Diag(tagLine, 0, 1, "<$name> is never finished: the file ends inside the tag", "xml", "XML-TAG"))
                return out
            }
            advance(j + 1)
            if (closing) {
                val top = stack.lastOrNull()
                if (top == null) {
                    out.add(Diag(tagLine, 0, 1, "</$name> closes nothing: no tag is open here", "xml", "XML-TAG"))
                } else if (top.first != name) {
                    out.add(Diag(tagLine, 0, 1, "</$name> does not match <${top.first}> opened at line ${top.second + 1}", "xml", "XML-TAG"))
                    stack.removeAt(stack.size - 1)
                } else {
                    stack.removeAt(stack.size - 1)
                }
            } else if (!selfClosing) {
                stack.add(name to tagLine)
            }
        }
        // WHAT IS LEFT OPEN IS REPORTED IN THE ORDER IT WAS OPENED, so the first finding is the outermost mistake rather
        // than the last line of the file.
        for ((name, at) in stack) out.add(Diag(at, 0, 1, "<$name> is never closed", "xml", "XML-TAG"))
        return out
    }

    // ------------------------------------------------------------- Dockerfile

    /**
     * A DOCKERFILE'S FIRST INSTRUCTION MUST BE `FROM`, AND NOTHING IN THE APP SAID SO: the file opened, the grammar
     * coloured it, and the first sign of trouble was `docker build` refusing it - a round trip to the server for a typo
     * the editor could see.
     *
     * `ARG` MAY COME FIRST: it is how a base image variable is set (`ARG BASE`, then `FROM $BASE`), so it is accepted
     * ahead of the first `FROM` and nothing else is. Comments, blank lines and parser directives (`# syntax=`,
     * `# escape=`) are not instructions, and `# escape=` is honoured before the first instruction because it changes
     * which character continues a line.
     *
     * TWO THINGS THAT WOULD OTHERWISE BE READ AS INSTRUCTIONS. A heredoc body (`RUN <<EOF` ... `EOF`) holds text that is
     * a shell script, not Dockerfile syntax, so the body is skipped to its terminator - a `FROM` line inside one is
     * content. And a line ending in the escape character continues the instruction above it, so the word after the
     * continuation is not an instruction of its own. The second finding here falls out of the same scan: a file whose
     * last instruction still ends in the escape character is incomplete, and that is reported at that line.
     */
    internal fun checkDockerfile(text: String): List<Diag> {
        if (text.isBlank()) return emptyList()
        val out = ArrayList<Diag>()
        var escape = '\\'
        var heredoc: String? = null     // terminator of the heredoc we are inside, prefixed with '-' when tabs are allowed
        var continued = false
        var first: String? = null
        var firstLine = -1
        var lastLine = -1
        var line = 0
        var start = 0
        while (start <= text.length) {
            val nl = text.indexOf('\n', start)
            val end = if (nl < 0) text.length else nl
            var raw = text.substring(start, end)
            if (raw.endsWith("\r")) raw = raw.dropLast(1)
            start = if (nl < 0) text.length + 1 else nl + 1
            if (line < 2 && raw.startsWith("# escape=")) escape = raw.removePrefix("# escape=").trim().firstOrNull() ?: escape
            val t = raw.trimStart()
            if (heredoc != null) {
                val term = heredoc!!
                val body = raw.let { if (term.startsWith("-")) it.trimStart('\t') else it.trim() }
                if (body == term.removePrefix("-")) heredoc = null
                line++
                continue
            }
            // A blank line or a comment does not end a continued instruction: Docker strips both before it reads the
            // instruction, so a file whose last line still ends in the escape character is incomplete even though the
            // line after it is empty.
            if (t.isEmpty() || t.startsWith("#")) { line++; continue }
            if (!continued) {
                val word = t.takeWhile { !it.isWhitespace() }.uppercase()
                if (first == null) { first = word; firstLine = line }
            }
            heredocTerminator(t)?.let { heredoc = it }
            lastLine = line
            continued = t.trimEnd().endsWith(escape)
            line++
        }
        if (first != null && first != "FROM" && first != "ARG") {
            out.add(Diag(firstLine, 0, 1, "A Dockerfile must begin with FROM (ARG may come first), and this one begins with $first", "dockerfile", "DOCKER-FIRST"))
        }
        if (continued) out.add(Diag(lastLine, 0, 1, "This instruction continues past the end of the file", "dockerfile", "DOCKER-CONT"))
        return out
    }

    /** The terminator of a heredoc opened on this line, or null: `<<EOF`, `<<-EOF`, `<<'EOF'`, `<<"EOF"`. */
    private fun heredocTerminator(s: String): String? {
        val i = s.indexOf("<<")
        if (i < 0) return null
        var j = i + 2
        var dash = false
        if (j < s.length && s[j] == '-') { dash = true; j++ }
        val quoted = j < s.length && (s[j] == '"' || s[j] == '\'')
        if (quoted) j++
        val from = j
        while (j < s.length && (s[j].isLetterOrDigit() || s[j] == '_')) j++
        if (j == from) return null
        return (if (dash) "-" else "") + s.substring(from, j)
    }

    // -------------------------------------------------------------- Markdown

    /**
     * A FENCED CODE BLOCK THAT IS NEVER CLOSED SWALLOWS THE REST OF THE DOCUMENT: every heading, list and link below it
     * renders as one grey block, and the reader's page looks truncated rather than broken - there is nothing on screen
     * that says which line did it. The app colours .md files and said nothing about it, so the mistake survived until
     * someone opened the rendered page.
     *
     * THE CLOSING RULE IS CommonMark'S, NOT A GUESS: a closing fence uses the same character as the opening one, at least
     * as many of them, and carries nothing else on the line - a run with text after it is content, which is why a
     * ```kotlin line inside a block does not end it. Lines indented four or more spaces are an indented code block rather
     * than a fence, and a fence inside a block quote (a line starting with `>`) is left alone: reading those correctly
     * needs the quote context this checker does not keep, and saying nothing is better than red-ing a correct file.
     */
    internal fun checkMarkdown(text: String): List<Diag> {
        if (text.isBlank()) return emptyList()
        var openChar = ' '
        var openLen = 0
        var openLine = -1
        var line = 0
        var start = 0
        while (start <= text.length) {
            val nl = text.indexOf('\n', start)
            val end = if (nl < 0) text.length else nl
            var raw = text.substring(start, end)
            if (raw.endsWith("\r")) raw = raw.dropLast(1)
            start = if (nl < 0) text.length + 1 else nl + 1
            val fence = markdownFence(raw)
            if (openLine < 0) {
                if (fence != null) { openChar = fence.first; openLen = fence.second; openLine = line }
            } else if (fence != null && fence.first == openChar && fence.second >= openLen && fence.third.isEmpty()) {
                openLine = -1
            }
            line++
        }
        return if (openLine < 0) {
            emptyList()
        } else {
            listOf(Diag(openLine, 0, 1, "Code fence opened here is never closed", "markdown", "MD-FENCE"))
        }
    }

    /** The fence a line opens or closes: its character, its run length, and the info string after it (empty for a close). */
    private fun markdownFence(raw: String): Triple<Char, Int, String>? {
        val indent = raw.takeWhile { it == ' ' }.length
        if (indent > 3) return null
        val body = raw.substring(indent)
        if (body.startsWith(">")) return null
        val ch = when {
            body.startsWith("```") -> '`'
            body.startsWith("~~~") -> '~'
            else -> return null
        }
        val n = body.takeWhile { it == ch }.length
        if (n < 3) return null
        return Triple(ch, n, body.substring(n).trim())
    }

    // ------------------------------------------------------------------ TOML

    /**
     * A TOML FILE THAT NAMES THE SAME KEY OR THE SAME TABLE TWICE IS INVALID, and the app shipped no checker for it: the
     * editor coloured pyproject.toml, Cargo.toml and every .ini that borrows the grammar, and the first sign of trouble
     * was the tool that read the file refusing it - usually after a merge, where the duplicate arrived by hand.
     *
     * WHAT IT CANNOT SEE IS NAMED RATHER THAN GUESSED. Two dotted keys that collide only after resolution (`a.b` here and
     * `[a]` plus `b` there) are two different texts, and saying they collide needs a real parser; a key inside an inline
     * table in an array belongs to that table, not the one around it, so nothing is recorded while a bracket is open. The
     * checks here are the ones that are exact on the text: the same key in the same table, and the same `[table]` header
     * declared twice. `[[array]]` may repeat by definition and is never reported.
     *
     * COMMENTS AND STRINGS ARE STRIPPED FIRST, INCLUDING MULTI-LINE STRINGS. A `#` inside a quoted value is content, a
     * `b = 1` line inside a triple-quoted block is content, and a key such as `"a=b"` contains the separator it is named
     * after - a checker that read any of those as syntax would red a correct file, which is worse than no checker.
     */
    internal fun checkToml(text: String): List<Diag> {
        if (text.isBlank()) return emptyList()
        val out = ArrayList<Diag>()
        val tables = HashSet<String>()
        val keys = HashMap<String, MutableSet<String>>()
        var table = ""
        var arrayTables = 0
        var multi: String? = null      // an open triple-quoted string: 3 quotes of one kind
        var depth = 0                  // open [ ] { } inside a value
        var line = 0
        var start = 0
        while (start <= text.length) {
            val nl = text.indexOf('\n', start)
            val end = if (nl < 0) text.length else nl
            var raw = text.substring(start, end)
            if (raw.endsWith("\r")) raw = raw.dropLast(1)
            start = if (nl < 0) text.length + 1 else nl + 1
            if (multi != null) {
                val close = raw.indexOf(multi)
                if (close >= 0) {
                    val (d, m) = scanTomlValue(raw, close + 3, depth, null)
                    depth = d; multi = m
                }
                line++
                continue
            }
            val code = stripTomlComment(raw)
            val trimmed = code.trim()
            if (trimmed.isEmpty()) { line++; continue }
            if (depth == 0 && trimmed.startsWith("[")) {
                val isArray = trimmed.startsWith("[[")
                val close = if (isArray) trimmed.indexOf("]]") else trimmed.indexOf(']')
                if (close < 0) { line++; continue }
                val name = trimmed.substring(if (isArray) 2 else 1, close).trim()
                if (name.isEmpty()) { line++; continue }
                if (isArray) {
                    // [[x]] may appear any number of times, and each one starts a new table for the keys that follow.
                    table = name + "\u0000" + (arrayTables++)
                } else {
                    if (!tables.add(name)) out.add(Diag(line, 1, 1, "Duplicate table [$name]", "toml", "TOML-DUP"))
                    table = name
                }
                line++
                continue
            }
            if (depth == 0) {
                val eq = tomlKeyEnd(code)
                if (eq >= 0) {
                    val key = code.substring(0, eq).trim()
                    if (key.isNotEmpty() && !keys.getOrPut(table) { HashSet() }.add(key)) {
                        out.add(Diag(line, 0, 1, "Duplicate key \"$key\" in this table", "toml", "TOML-DUP"))
                    }
                    val (d, m) = scanTomlValue(code, eq + 1, depth, null)
                    depth = d; multi = m
                }
            } else {
                val (d, m) = scanTomlValue(code, 0, depth, null)
                depth = d; multi = m
            }
            line++
        }
        return out
    }

    /** The text up to a `#` that starts a comment, leaving quotes alone: `a = "x # y"` keeps its hash. */
    private fun stripTomlComment(s: String): String {
        var q = ' '
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (q != ' ') { if (c == q) q = ' '; i++; continue }
            if (c == '"' || c == '\'') { q = c; i++; continue }
            if (c == '#') return s.substring(0, i)
            i++
        }
        return s
    }

    /** Index of the `=` that separates key from value, outside quotes, or -1 when the line is not an assignment. */
    private fun tomlKeyEnd(s: String): Int {
        var q = ' '
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (q != ' ') { if (c == q) q = ' '; i++; continue }
            if (c == '"' || c == '\'') { q = c; i++; continue }
            if (c == '=') return i
            i++
        }
        return -1
    }

    /** Track brackets and a triple-quoted string across the value part of a line. */
    private fun scanTomlValue(s: String, from: Int, depth0: Int, multi0: String?): Pair<Int, String?> {
        var depth = depth0
        var multi = multi0
        var i = from
        while (i < s.length) {
            if (multi != null) {
                val close = s.indexOf(multi, i)
                if (close < 0) return depth to multi
                i = close + 3
                multi = null
                continue
            }
            if (s.startsWith("\"\"\"", i)) { multi = "\"\"\""; i += 3; continue }
            if (s.startsWith("'''", i)) { multi = "'''"; i += 3; continue }
            when (s[i]) {
                '"' -> { val close = skipTomlString(s, i, '"'); if (close < 0) return depth to multi; i = close; continue }
                '\'' -> { val close = skipTomlString(s, i, '\''); if (close < 0) return depth to multi; i = close; continue }
                '[', '{' -> depth++
                ']', '}' -> if (depth > 0) depth--
            }
            i++
        }
        return depth to multi
    }

    /** Index just past the closing quote of the single-line string opening at [from], or -1 when it does not close. */
    private fun skipTomlString(s: String, from: Int, quote: Char): Int {
        var i = from + 1
        while (i < s.length) {
            if (quote == '"' && s[i] == '\\') { i += 2; continue }
            if (s[i] == quote) return i + 1
            i++
        }
        return -1
    }

    // ------------------------------------------------------------------ YAML

    /**
     * YAML INDENTATION CANNOT CONTAIN A TAB, and nothing in the app said so: a pasted or generated .yaml file opened,
     * the grammar coloured it, and the first sign of trouble was whatever read the file later refusing it - or, worse,
     * reading a different document than the one on screen, because a tab that a tool expanded to eight columns is not
     * the indentation the file means.
     *
     * WHERE A TAB IS LEGAL, AND HOW THAT IS DECIDED. A tab is content - not indentation - inside a quoted scalar, inside
     * a block scalar's body, and anywhere inside a flow collection, where indentation carries no meaning at all. The
     * scan therefore keeps three pieces of state across lines (the open block scalar's indentation, the open flow
     * brackets, and an unterminated quote) and only judges a line that is outside all three. That is the difference
     * between this and a checker that reds a correct file, which is worse than no checker.
     *
     * TWO FINDINGS, BECAUSE THE TWO CASES DIFFER IN HOW SURE THEY ARE. A line whose first character is a tab is reported
     * whatever follows it: indentation may not hold a tab and a block scalar's body is indented past its key, so no
     * legal reading puts a tab in the first column. A tab after some spaces is reported only when what follows it is
     * structure - a mapping key or a sequence entry - because a plain scalar can continue on the next line and the tab
     * there is content. `key: first` and then `  \tsecond` is legal YAML; the same line as `  \tname: value` is not.
     */
    internal fun checkYaml(text: String): List<Diag> {
        if (text.isEmpty()) return emptyList()
        val out = ArrayList<Diag>()
        var line = 0
        var start = 0
        var blockIndent = -1     // indent of the block scalar whose body we are in, or -1
        var flow = 0             // open [ and { across lines
        var quote = ' '          // an unterminated ' or " from an earlier line, or ' '
        while (start <= text.length) {
            val nl = text.indexOf('\n', start)
            val end = if (nl < 0) text.length else nl
            var raw = text.substring(start, end)
            if (raw.endsWith("\r")) raw = raw.dropLast(1)
            start = if (nl < 0) text.length + 1 else nl + 1

            // A BLOCK SCALAR'S BODY IS CONTENT, so its tabs are not judged. It ends at the first non-blank line that is
            // not indented past the key, and that line is then read as YAML again below.
            if (blockIndent >= 0) {
                val spaces = raw.takeWhile { it == ' ' }.length
                if (raw.isBlank() || spaces > blockIndent) { line++; continue }
                blockIndent = -1
            }
            if (raw.isBlank()) { line++; continue }

            // A QUOTE OR A FLOW COLLECTION OPEN ACROSS LINES means this line is inside a scalar or a bracketed node, where
            // indentation is content or meaningless. It is scanned only to keep that state honest.
            if (quote != ' ' || flow > 0) {
                val (f, q) = scanYamlState(raw, 0, flow, quote)
                flow = f; quote = q
                line++
                continue
            }

            var lead = raw.takeWhile { it == ' ' || it == '\t' }
            val content = raw.substring(lead.length)
            if (content.isEmpty() || content.startsWith("#")) {
                // A comment carries no indentation rule of its own: `\t# note` is legal, and judging it would be noise.
                line++
                continue
            }
            if (lead.contains('\t')) {
                val first = lead[0] == '\t'
                if (first || looksLikeYamlStructure(content)) {
                    out.add(Diag(line, 0, 1, "Tab in YAML indentation: YAML indents with spaces", "yaml", "TAB"))
                }
            }
            // The header of a block scalar opens a body whose tabs are content: `key: |`, `key: >-`, `- |2`, and the
            // indent is the spaces before it.
            if (blockScalarHeader(content)) blockIndent = raw.takeWhile { it == ' ' }.length
            val (f, q) = scanYamlState(raw, lead.length, flow, quote)
            flow = f; quote = q
            line++
        }
        return out
    }

    /** True when [content] opens a YAML value rather than continuing a scalar: `key: ...` or `- ...`. */
    private fun looksLikeYamlStructure(content: String): Boolean {
        if (content == "-" || content.startsWith("- ")) return true
        return YAML_KEY.containsMatchIn(content)
    }

    private val YAML_KEY = Regex("""^("[^"]*"|'[^']*'|[^\s:#][^:#]*?)\s*:(\s|$)""")

    /**
     * True when [content] is a block scalar header: an optional `- ` for a sequence entry, an optional `key:`, then `|`
     * or `>` with the chomping and indentation indicators YAML allows. A bare `|` at the top of a document is one too.
     */
    private val YAML_BLOCK_HEADER = Regex("""^(-[ \t]+)?([^#]*?:[ \t]*)?[|>][+-]?\d*[ \t]*(#.*)?$""")

    private fun blockScalarHeader(content: String): Boolean = YAML_BLOCK_HEADER.containsMatchIn(content)

    /**
     * Walk [s] and return the open flow depth and quote as they stand at its end.
     *
     * A QUOTE ONLY OPENS A SCALAR WHERE A SCALAR CAN BEGIN - after `:`, `-`, `[`, `{`, `,` or at the start of the content.
     * An apostrophe inside a plain scalar ("it's fine") is then not mistaken for the start of a quoted one, which would
     * otherwise swallow the rest of the file and silently stop the checker from looking at it.
     */
    private fun scanYamlState(s: String, from: Int, flow0: Int, quote0: Char): Pair<Int, Char> {
        var flow = flow0
        var quote = quote0
        var last = ' '
        var i = from
        while (i < s.length) {
            val c = s[i]
            if (quote != ' ') {
                if (quote == '"' && c == '\\') { i += 2; continue }
                if (c == quote) {
                    if (quote == '\'' && i + 1 < s.length && s[i + 1] == '\'') { i += 2; continue }
                    quote = ' '
                }
                i++
                continue
            }
            if (c == '#' && (i == from || s[i - 1] == ' ' || s[i - 1] == '\t')) break
            when (c) {
                '"', '\'' -> if (last == ' ' || last == ':' || last == '-' || last == '[' || last == '{' || last == ',') quote = c
                '[' , '{' -> flow++
                ']', '}' -> if (flow > 0) flow--
            }
            if (c != ' ') last = c
            i++
        }
        return flow to quote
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
