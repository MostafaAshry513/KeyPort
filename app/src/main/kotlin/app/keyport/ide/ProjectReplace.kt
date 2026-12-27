package app.keyport.ide

import java.io.File
import java.util.regex.PatternSyntaxException

/** Search options shared by find in files and replace in files. */
data class SearchOpts(val regex: Boolean = false, val caseSensitive: Boolean = false, val wholeWord: Boolean = false)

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

    /** Longest selection used as a search text; a whole file selected is not what the user meant to search for. */
    const val MAX_SELECTION = 200

    /**
     * The editor selection as the search text of the folder prompts, or "" when it cannot be one.
     *
     * One line only: the prompt is a single line, so a selection with a line break in it would be searched for as
     * something the user never saw. Trimmed at both ends, because a selection dragged over a line often carries the
     * spaces around the word; a selection that is only spaces gives "" rather than an empty search. Bounded by
     * [MAX_SELECTION]. Callers pass null when nothing is selected, which also gives "".
     */
    fun selectionForFind(raw: String?): String {
        if (raw == null) return ""
        if (raw.contains('\n') || raw.contains('\r')) return ""
        val t = raw.trim()
        if (t.isEmpty() || t.length > MAX_SELECTION) return ""
        return t
    }

    /**
     * Why a file in the plan was left alone. A CLOSED SET, and each token is what a row asserts: a reason written as
     * prose cannot be asserted, so the evidence cell would have to match a sentence that the next wording change
     * breaks. Two of the causes look the same from the user's side - the write could not open, and the write threw -
     * and they are one token here ([WRITE_FAILED]) rather than a distinction no row could see.
     */
    enum class Skip(val token: String) {
        UNSAVED("unsaved"),
        CHANGED_ON_SERVER("changed-on-server"),
        CHANGED_SINCE_PLAN("changed-since-plan"),
        WRITE_FAILED("write-failed"),
    }

    /** One skip, as the log carries it: the file by name and the reason as its token. */
    fun skipLine(label: String, why: Skip): String = "$label reason=${why.token}"

    /**
     * What a replace says about the files it did NOT touch: up to [limit] of them by name, then how many more.
     *
     * The toast used to say only how many were skipped, so a user who replaced across a folder could not tell which
     * file still held the old text - five different causes all became one number. Named, the user can go and look at
     * that file; the count alone sends them to diff the folder by hand.
     */
    fun skipNote(labels: List<String>, limit: Int = 3): String {
        if (labels.isEmpty()) return ""
        val named = labels.take(limit).joinToString(", ")
        val more = labels.size - limit
        return ", ${labels.size} skipped: $named" + if (more > 0) " and $more more (see replace.skip in the log)" else ""
    }

    fun compile(q: String, o: SearchOpts): Regex {
        if (q.isEmpty()) throw BadPattern("empty pattern")
        val flags = HashSet<RegexOption>()
        flags.add(RegexOption.MULTILINE)
        if (!o.caseSensitive) flags.add(RegexOption.IGNORE_CASE)
        val re = try {
            // WHOLE WORD IS THE SAME RULE THE EDITOR USES, through the same boundary wrapper: FindPattern says what the
            // engine is handed, and this is the in-files half of that answer, so the two searches cannot disagree.
            when {
                o.regex -> Regex(q, flags)
                o.wholeWord -> Regex("\\b" + Regex.escape(q) + "\\b", flags)
                else -> Regex(Regex.escape(q), flags)
            }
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
 * On-disk snapshots of the last few replaces, so the replace before the last one can be undone too: the store used to
 * hold a single snapshot and the next replace deleted it. The newest snapshot sits at [dir] itself (manifest.tsv plus
 * i.old and i.new per file), and the older ones under dir/older/N, which keeps every reader of the newest on the path
 * it already used. Only restores a file when it still equals what THAT replace wrote, so undoing an older level is not
 * blocked by files a newer replace changed.
 *
 * A snapshot is capped in files ([maxFiles]) and bytes ([maxBytes]), and the folder in total ([totalBytes]): past a cap
 * the oldest snapshot goes rather than the folder growing without bound, and what was left out is written to [notes]
 * so the user hears it instead of a replace failing because its undo did not fit.
 */
class ReplaceUndo(
    private val dir: File,
    private val maxLevels: Int = MAX_LEVELS,
    private val maxFiles: Int = MAX_FILES,
    private val maxBytes: Long = MAX_BYTES,
    private val totalBytes: Long = TOTAL_BYTES,
) {
    class Entry(val remote: Boolean, val src: String, val label: String, val old: ByteArray, val new: ByteArray)

    /** What the caps did to the newest snapshot, in the user's words; empty when nothing was left out or dropped. */
    val notes = ArrayList<String>()

    private val tmp = File(dir.parentFile, dir.name + ".tmp")
    private val older = File(dir, "older")
    private var n = 0
    private var leftOut = 0
    private var bytes = 0L

    /** Start a new snapshot in a side folder. The snapshots already kept stay until [commit] with at least one write. */
    fun begin() { tmp.deleteRecursively(); tmp.mkdirs(); n = 0; leftOut = 0; bytes = 0L }

    /** Persist [e] BEFORE its file is written, so a crash mid-apply still leaves an undo. */
    fun append(e: Entry) {
        val size = e.old.size.toLong() + e.new.size
        if (n >= maxFiles || bytes + size > maxBytes) { leftOut++; return }
        File(tmp, "$n.old").writeBytes(e.old)
        File(tmp, "$n.new").writeBytes(e.new)
        File(tmp, "manifest.tsv").appendText((if (e.remote) "R" else "L") + "\t" + e.src.replace('\t', ' ') + "\t" + e.label.replace('\t', ' ') + "\n")
        n++
        bytes += size
    }

    /** Keep the new snapshot when [wrote] > 0, otherwise drop it and keep the snapshots already kept. */
    fun commit(wrote: Int) {
        notes.clear()
        if (leftOut > 0) notes.add("undo covers $n of ${n + leftOut} files, the rest did not fit")
        if (wrote <= 0) { tmp.deleteRecursively(); return }
        // Retire the snapshot an undo would have read into older/, so the new one can take its place at the top.
        if (File(dir, "manifest.tsv").exists()) {
            val into = File(older, "${(olderSeqs().lastOrNull() ?: -1) + 1}")
            into.mkdirs()
            for (f in (dir.listFiles() ?: emptyArray()).filter { it.isFile }) f.renameTo(File(into, f.name))
        }
        dir.mkdirs()
        for (f in (tmp.listFiles() ?: emptyArray())) {
            val to = File(dir, f.name)
            to.delete()
            if (!f.renameTo(to)) { f.copyTo(to, true); f.delete() }
        }
        tmp.deleteRecursively()
        trim()
    }

    /** Forget the newest snapshot after it was undone, so the next undo reaches the replace before it. */
    fun drop() {
        for (f in (dir.listFiles() ?: emptyArray()).filter { it.isFile }) f.delete()
        val kept = olderSeqs()
        if (kept.isNotEmpty()) {
            val from = File(older, "${kept.last()}")
            for (f in (from.listFiles() ?: emptyArray())) f.renameTo(File(dir, f.name))
            from.deleteRecursively()
        }
        if (!File(dir, "manifest.tsv").exists()) dir.deleteRecursively()
    }

    /** Older snapshot folders, oldest first. */
    private fun olderSeqs(): List<Int> = (older.listFiles() ?: emptyArray())
        .filter { it.isDirectory && File(it, "manifest.tsv").exists() }
        .mapNotNull { it.name.toIntOrNull() }
        .sorted()

    /** Every snapshot, newest first. */
    private fun levels(): List<File> {
        val out = ArrayList<File>()
        if (File(dir, "manifest.tsv").exists()) out.add(dir)
        olderSeqs().sortedDescending().forEach { out.add(File(older, "$it")) }
        return out
    }

    private fun bytesOf(d: File): Long = (d.listFiles() ?: emptyArray()).filter { it.isFile }.sumOf { it.length() }

    /** Drop the oldest snapshots until the newest [maxLevels] are left and the folder is under [totalBytes]. */
    private fun trim() {
        val all = levels()
        var kept = all.size
        var total = all.sumOf { bytesOf(it) }
        var said = false
        for (d in all.asReversed()) {
            if (kept <= maxLevels && total <= totalBytes) break
            if (d == dir) break
            val b = bytesOf(d)
            d.deleteRecursively()
            total -= b
            kept--
            if (!said) { notes.add("undo dropped an older replace to stay under the size cap"); said = true }
        }
    }

    fun save(entries: List<Entry>) {
        if (entries.isEmpty()) return
        begin(); entries.forEach { append(it) }; commit(entries.size)
    }

    /** The snapshot an undo would read: the one being written right now if a crash left it, otherwise the newest. */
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

    companion object {
        /** Replaces that can be undone one after another. */
        const val MAX_LEVELS = 5
        /** Files one snapshot may record; the plan itself stops at 300. */
        const val MAX_FILES = 300
        /** Bytes one snapshot may record, and the whole folder. */
        const val MAX_BYTES = 12L * 1024 * 1024
        const val TOTAL_BYTES = 32L * 1024 * 1024
    }
}
