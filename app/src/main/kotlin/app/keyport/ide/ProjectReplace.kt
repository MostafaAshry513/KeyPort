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
    fun replacement(repl: String, o: SearchOpts): String = repl

    /** Returns the new text and number of replacements, or null when nothing matches. */
    fun replaceAll(text: String, re: Regex, repl: String, o: SearchOpts): Pair<String, Int>? {
        var n = 0
        val rep = replacement(repl, o)
        val out = try {
            re.replace(text) { m -> n++; m.groups.let { _ -> expand(m, rep, o.regex) } }
        } catch (e: IndexOutOfBoundsException) {
            throw BadPattern("replacement uses a group that does not exist")
        } catch (e: IllegalArgumentException) {
            throw BadPattern(e.message ?: "bad replacement")
        }
        return if (n == 0) null else out to n
    }

    /** Expand $n / ${name} / \$ in [rep] for match [m] (same rules as Java's replacement strings). */
    private fun expand(m: MatchResult, rep: String, regex: Boolean = true): String {
        val sb = StringBuilder()
        var i = 0
        while (i < rep.length) {
            val c = rep[i]
            if (regex && c == '\\' && i + 1 < rep.length) { val d = rep[i + 1]; sb.append(when (d) { 'n' -> '\n'; 't' -> '\t'; else -> d }); i += 2; continue }
            if (regex && c == '$' && i + 1 < rep.length) {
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

    private fun expand2(repl: String, o: SearchOpts, m: MatchResult): String = expand(m, replacement(repl, o), o.regex)

    /**
     * Matching lines for the search palette: (1-based line, trimmed preview).
     *
     * Matches are found in the whole text, not line by line: the regex is compiled with MULTILINE and may span a line
     * break, and a per-line test both hid those matches from the palette while replaceAll applied them and listed a
     * match that starts on a line with no match of its own. A match that spans lines is listed on the line it starts on.
     */
    fun matchLines(text: String, re: Regex, limit: Int): List<Pair<Int, String>> {
        if (limit <= 0) return emptyList()
        val out = ArrayList<Pair<Int, String>>()
        var line = 1
        var lineStart = 0
        var scanned = 0
        var lastLine = -1
        for (m in re.findAll(text)) {
            val at = m.range.first
            while (scanned < at) { if (text[scanned] == '\n') { line++; lineStart = scanned + 1 }; scanned++ }
            if (line == lastLine) continue
            lastLine = line
            var le = text.indexOf('\n', lineStart); if (le < 0) le = text.length
            out.add(line to text.substring(lineStart, le).trim().take(80))
            if (out.size >= limit) break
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

    private val tmp = File(dir.parentFile, dir.name + ".tmp")
    private var n = 0

    /** Start a new snapshot in a side folder. The previous snapshot stays until [commit] with at least one write. */
    fun begin() { tmp.deleteRecursively(); tmp.mkdirs(); n = 0 }

    /** Persist [e] BEFORE its file is written, so a crash mid-apply still leaves an undo. */
    fun append(e: Entry) {
        File(tmp, "$n.old").writeBytes(e.old)
        File(tmp, "$n.new").writeBytes(e.new)
        File(tmp, "manifest.tsv").appendText((if (e.remote) "R" else "L") + "\t" + e.src.replace('\t', ' ') + "\t" + e.label.replace('\t', ' ') + "\n")
        n++
    }

    /** Keep the new snapshot when [wrote] > 0, otherwise drop it and keep the previous one. */
    fun commit(wrote: Int) {
        if (wrote <= 0) { tmp.deleteRecursively(); return }
        dir.deleteRecursively()
        if (!tmp.renameTo(dir)) { tmp.copyRecursively(dir, true); tmp.deleteRecursively() }
    }

    fun save(entries: List<Entry>) {
        if (entries.isEmpty()) return
        begin(); entries.forEach { append(it) }; commit(entries.size)
    }

    private fun cur(): File = if (File(tmp, "manifest.tsv").exists()) tmp else dir

    fun load(): List<Entry> {
        val d = cur()
        val mf = File(d, "manifest.tsv")
        if (!mf.exists()) return emptyList()
        return mf.readLines().filter { it.isNotBlank() }.mapIndexedNotNull { i, line ->
            val p = line.split('\t')
            val o = File(d, "$i.old"); val n = File(d, "$i.new")
            if (p.size < 3 || !o.exists() || !n.exists()) null else Entry(p[0] == "R", p[1], p[2], o.readBytes(), n.readBytes())
        }
    }

    fun clear() { dir.deleteRecursively(); tmp.deleteRecursively() }
    fun exists() = File(cur(), "manifest.tsv").exists()
}
