package app.keyport.ide

import java.io.File
import java.util.regex.PatternSyntaxException

/** Search options shared by find in files and replace in files. */
data class SearchOpts(val regex: Boolean = false, val caseSensitive: Boolean = false)

/** One file that would change. [src] is whatever the caller needs to write it back (a Uri string or a remote path). */
class FileChange(
    val remote: Boolean,
    val src: String,
    val label: String,
    val old: String,
    val new: String,
    val count: Int,
    val info: EncodingInfo,
    val mtime: Long = 0L,
    val firstLine: Int = 1,
    val sample: String = "",
) {
    var included = true
}

/** Pure search/replace logic. No Android types. */
object ProjectReplace {
    const val MAX_FILE_BYTES = 1_000_000

    class BadPattern(msg: String) : Exception(msg)

    fun compile(q: String, o: SearchOpts): Regex {
        if (q.isEmpty()) throw BadPattern("empty pattern")
        val flags = HashSet<RegexOption>()
        flags.add(RegexOption.MULTILINE)
        if (!o.caseSensitive) flags.add(RegexOption.IGNORE_CASE)
        val re = try {
            if (o.regex) Regex(q, flags) else Regex(Regex.escape(q), flags)
        } catch (e: PatternSyntaxException) {
            throw BadPattern(e.description ?: "bad pattern")
        }
        if (o.regex && re.matches("")) throw BadPattern("pattern matches empty text")
        return re
    }

    /** Replacement text for one match. In regex mode $1 and ${name} expand; otherwise the text is literal. */
    fun replacement(repl: String, o: SearchOpts): String = if (o.regex) repl else Regex.escapeReplacement(repl)

    /** Returns the new text and number of replacements, or null when nothing matches. */
    fun replaceAll(text: String, re: Regex, repl: String, o: SearchOpts): Pair<String, Int>? {
        var n = 0
        val rep = replacement(repl, o)
        val out = try {
            re.replace(text) { m -> n++; m.groups.let { _ -> expand(m, rep) } }
        } catch (e: IndexOutOfBoundsException) {
            throw BadPattern("replacement uses a group that does not exist")
        } catch (e: IllegalArgumentException) {
            throw BadPattern(e.message ?: "bad replacement")
        }
        return if (n == 0) null else out to n
    }

    /** Expand $n / ${name} / \$ in [rep] for match [m] (same rules as Java's replacement strings). */
    private fun expand(m: MatchResult, rep: String): String {
        val sb = StringBuilder()
        var i = 0
        while (i < rep.length) {
            val c = rep[i]
            if (c == '\\' && i + 1 < rep.length) { val d = rep[i + 1]; sb.append(when (d) { 'n' -> '\n'; 't' -> '\t'; else -> d }); i += 2; continue }
            if (c == '$' && i + 1 < rep.length) {
                if (rep[i + 1] == '{') {
                    val e = rep.indexOf('}', i + 2)
                    if (e < 0) throw IllegalArgumentException("unterminated \${")
                    val name = rep.substring(i + 2, e)
                    val g = (m.groups as? MatchNamedGroupCollection)?.get(name) ?: throw IllegalArgumentException("no group $name")
                    sb.append(g.value); i = e + 1; continue
                }
                if (rep[i + 1].isDigit()) {
                    val idx = rep[i + 1] - '0'
                    if (idx >= m.groups.size) throw IndexOutOfBoundsException()
                    sb.append(m.groups[idx]?.value ?: ""); i += 2; continue
                }
            }
            sb.append(c); i++
        }
        return sb.toString()
    }

    /** 1-based line of the first match and a short before/after sample. */
    fun sampleOf(text: String, re: Regex, repl: String, o: SearchOpts): Pair<Int, String> {
        val m = re.find(text) ?: return 1 to ""
        val line = text.substring(0, m.range.first).count { it == '\n' } + 1
        val ls = text.lastIndexOf('\n', m.range.first - 1) + 1
        var le = text.indexOf('\n', m.range.first); if (le < 0) le = text.length
        val before = text.substring(ls, le).trim()
        val after = try { re.replaceFirst(text.substring(ls, le), expand2(repl, o, m)).trim() } catch (_: Exception) { "" }
        return line to "${before.take(40)} -> ${after.take(40)}"
    }

    private fun expand2(repl: String, o: SearchOpts, m: MatchResult): String = expand(m, replacement(repl, o))

    /** Matching lines for the search palette: (1-based line, trimmed preview). */
    fun matchLines(text: String, re: Regex, limit: Int): List<Pair<Int, String>> {
        val out = ArrayList<Pair<Int, String>>()
        var line = 1
        var pos = 0
        for (l in text.split("\n")) {
            if (re.containsMatchIn(l)) { out.add(line to l.trim().take(80)); if (out.size >= limit) break }
            line++
            pos += l.length + 1
        }
        return out
    }
}

/**
 * On-disk snapshot of the last replace so it can be undone. Layout: dir/manifest.tsv plus i.old and i.new per file.
 * Only restores a file when it still equals what the replace wrote.
 */
class ReplaceUndo(private val dir: File) {
    class Entry(val remote: Boolean, val src: String, val label: String, val old: ByteArray, val new: ByteArray)

    fun save(entries: List<Entry>) {
        dir.deleteRecursively()
        if (entries.isEmpty()) return
        dir.mkdirs()
        val sb = StringBuilder()
        entries.forEachIndexed { i, e ->
            File(dir, "$i.old").writeBytes(e.old)
            File(dir, "$i.new").writeBytes(e.new)
            sb.append(if (e.remote) "R" else "L").append('\t').append(e.src.replace('\t', ' ')).append('\t').append(e.label.replace('\t', ' ')).append('\n')
        }
        File(dir, "manifest.tsv").writeText(sb.toString())
    }

    fun load(): List<Entry> {
        val mf = File(dir, "manifest.tsv")
        if (!mf.exists()) return emptyList()
        return mf.readLines().filter { it.isNotBlank() }.mapIndexedNotNull { i, line ->
            val p = line.split('\t')
            val o = File(dir, "$i.old"); val n = File(dir, "$i.new")
            if (p.size < 3 || !o.exists() || !n.exists()) null else Entry(p[0] == "R", p[1], p[2], o.readBytes(), n.readBytes())
        }
    }

    fun clear() { dir.deleteRecursively() }
    fun exists() = File(dir, "manifest.tsv").exists()
}
