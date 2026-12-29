package app.keyport.ide

/**
 * A PROJECT'S OWN SNIPPETS, read from `.keyport/snippets.json`.
 *
 * [SnippetEngine.expandAll] has taken `extra: List<Snippet>` and checked it BEFORE the built-in pack since it was
 * written, with a comment saying so - and no call site ever passed it. So the engine has had the seam for a user's own
 * snippets all along and nothing ever fed it. This is the reading half: a TextMate `.snippets` file in, a list of
 * [Snippet] out, ready for that parameter.
 *
 * TEXTMATE'S FORMAT, because the engine already speaks TextMate's body syntax: `$1`, `${1:default}`, `$TM_FILENAME` and
 * `$0` all mean here what they mean there, so a pack copied from an editor works without translation. The shape is an
 * object of named snippets, each with a `prefix` and a `body`:
 *
 *     {
 *       "Log to the console": { "prefix": "log", "body": ["console.log($1);", "$0"] },
 *       "Guard":              { "prefix": "guard", "body": "if (!$1) return" }
 *     }
 *
 * NOTHING IS DROPPED IN SILENCE, which is the rule this file is built around. A parser that quietly skips half a pack
 * leaves the author with a file that looks right and a prefix that does nothing, and there is no way for them to tell
 * which half they lost. So every entry that does not become a snippet is named in [Result.skipped] with its reason, and
 * a file that does not parse at all comes back as [Result.error] with no snippets rather than as an empty pack.
 *
 * THE TWO DECISIONS THE FORMAT LEAVES OPEN, both written down here and in the tests rather than left to a reader:
 *   - an entry with no `prefix` is SKIPPED and named. A snippet with no prefix can never be typed, so keeping it would
 *     put a row in the list that does nothing.
 *   - a DUPLICATE prefix keeps the FIRST and names the later one. First wins because that is what the file's own order
 *     says, and the author reads their file top to bottom.
 */
object SnippetPackFile {

    /**
     * @param snippets the pack, in file order, first prefix wins
     * @param skipped one line per entry that did not become a snippet, naming the entry and the reason
     * @param error set when the file is not readable as JSON at all; [snippets] is then empty
     */
    data class Result(
        val snippets: List<Snippet>,
        val skipped: List<String> = emptyList(),
        val error: String? = null,
    )

    /** Read a pack. An empty or blank file is an empty pack, not an error: a project may create the file and fill it later. */
    fun parse(text: String): Result {
        if (text.isBlank()) return Result(emptyList())
        val root = try {
            Json(text).parseDocument()
        } catch (e: Json.Bad) {
            return Result(emptyList(), error = "not a JSON object: " + e.message)
        }
        val entries = root as? Map<*, *> ?: return Result(emptyList(), error = "not a JSON object: the file's top level is not an object")
        val out = ArrayList<Snippet>()
        val skipped = ArrayList<String>()
        val taken = HashSet<String>()
        for ((rawName, rawValue) in entries) {
            val name = rawName as? String ?: continue
            val fields = rawValue as? Map<*, *>
            if (fields == null) {
                skipped.add("$name: not an object")
                continue
            }
            val prefixes = prefixesOf(fields["prefix"])
            if (prefixes.isEmpty()) {
                skipped.add("$name: no prefix")
                continue
            }
            val body = bodyOf(fields["body"])
            if (body == null) {
                skipped.add("$name: no body")
                continue
            }
            val prefix = prefixes.first()
            if (!taken.add(prefix)) {
                skipped.add("$name: prefix '$prefix' is already taken by an earlier snippet")
                continue
            }
            if (prefixes.size > 1) {
                skipped.add("$name: only the first prefix '$prefix' is used; ${prefixes.drop(1).joinToString(", ")} is not")
            }
            val description = fields["description"] as? String ?: ""
            out.add(Snippet(prefix = prefix, name = name, body = body, description = description))
        }
        return Result(out, skipped)
    }

    /** A prefix is a string, or an array of them, which the format allows. An array's later entries are reported, not dropped. */
    private fun prefixesOf(v: Any?): List<String> = when (v) {
        is String -> if (v.isBlank()) emptyList() else listOf(v)
        is List<*> -> v.filterIsInstance<String>().filter { it.isNotBlank() }
        else -> emptyList()
    }

    /** A body is a string, or the array of lines the format uses for multi-line snippets. */
    private fun bodyOf(v: Any?): String? = when (v) {
        is String -> v
        is List<*> -> v.filterIsInstance<String>().joinToString("\n")
        else -> null
    }

    /**
     * THE SMALLEST JSON READER THAT READS A PACK: objects, arrays, strings with escapes, numbers, booleans and null.
     *
     * Written here rather than taken from a library because the two candidates are both wrong for this file:
     * `org.json` is Android-only and this parser has to be provable on a bare JVM, and a full JSON library is a
     * dependency for one file that only ever holds strings and arrays of strings.
     *
     * It refuses what it cannot read, loudly, with a position: a pack that is half-read is the failure this whole file
     * exists to avoid, and a silent recovery would produce exactly that.
     */
    internal class Json(private val s: String) {
        class Bad(message: String) : Exception(message)

        private var i = 0

        fun parseDocument(): Any? {
            skipWs()
            val v = value()
            skipWs()
            if (i < s.length) throw Bad("trailing text at " + i)
            return v
        }

        private fun value(): Any? {
            if (i >= s.length) throw Bad("ended before a value")
            return when (val c = s[i]) {
                '{' -> obj()
                '[' -> arr()
                '"' -> str()
                't' -> literal("true", true)
                'f' -> literal("false", false)
                'n' -> literal("null", null)
                else -> if (c == '-' || c.isDigit()) num() else throw Bad("unexpected '" + c + "' at " + i)
            }
        }

        private fun obj(): Map<String, Any?> {
            val out = LinkedHashMap<String, Any?>()
            i++ // {
            skipWs()
            if (i < s.length && s[i] == '}') { i++; return out }
            while (true) {
                skipWs()
                if (i >= s.length || s[i] != '"') throw Bad("expected a key at " + i)
                val k = str()
                skipWs()
                if (i >= s.length || s[i] != ':') throw Bad("expected ':' after key '$k'")
                i++
                skipWs()
                out[k] = value()
                skipWs()
                if (i >= s.length) throw Bad("ended inside an object")
                when (s[i]) {
                    ',' -> { i++ }
                    '}' -> { i++; return out }
                    else -> throw Bad("expected ',' or '}' at " + i)
                }
            }
        }

        private fun arr(): List<Any?> {
            val out = ArrayList<Any?>()
            i++ // [
            skipWs()
            if (i < s.length && s[i] == ']') { i++; return out }
            while (true) {
                skipWs()
                out.add(value())
                skipWs()
                if (i >= s.length) throw Bad("ended inside an array")
                when (s[i]) {
                    ',' -> { i++ }
                    ']' -> { i++; return out }
                    else -> throw Bad("expected ',' or ']' at " + i)
                }
            }
        }

        private fun str(): String {
            i++ // "
            val b = StringBuilder()
            while (i < s.length) {
                when (val c = s[i]) {
                    '"' -> { i++; return b.toString() }
                    '\\' -> {
                        i++
                        if (i >= s.length) throw Bad("ended after a backslash")
                        when (val e = s[i]) {
                            '"' -> b.append('"')
                            '\\' -> b.append('\\')
                            '/' -> b.append('/')
                            'b' -> b.append('\b')
                            'f' -> b.append('\u000C')
                            'n' -> b.append('\n')
                            'r' -> b.append('\r')
                            't' -> b.append('\t')
                            'u' -> {
                                if (i + 4 >= s.length) throw Bad("short \\u escape at " + i)
                                val hex = s.substring(i + 1, i + 5)
                                val code = hex.toIntOrNull(16) ?: throw Bad("bad \\u escape '$hex'")
                                b.append(code.toChar())
                                i += 4
                            }
                            else -> throw Bad("unknown escape '\\" + e + "'")
                        }
                        i++
                    }
                    else -> { b.append(c); i++ }
                }
            }
            throw Bad("ended inside a string")
        }

        private fun num(): Double {
            val start = i
            if (i < s.length && s[i] == '-') i++
            while (i < s.length && (s[i].isDigit() || s[i] == '.' || s[i] == 'e' || s[i] == 'E' || s[i] == '+' || s[i] == '-')) i++
            return s.substring(start, i).toDoubleOrNull() ?: throw Bad("bad number at " + start)
        }

        private fun literal(word: String, v: Any?): Any? {
            if (!s.startsWith(word, i)) throw Bad("expected '$word' at " + i)
            i += word.length
            return v
        }

        private fun skipWs() {
            while (i < s.length && (s[i] == ' ' || s[i] == '\n' || s[i] == '\r' || s[i] == '\t')) i++
        }
    }
}
