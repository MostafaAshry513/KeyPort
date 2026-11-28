package app.keyport.ide

import java.io.File
import java.io.RandomAccessFile

enum class FileMode {
    /** Full editor: highlighting, LSP, outline, git gutter. */
    NORMAL,
    /** Whole file in memory but heavy features off: no LSP/outline/diagnostics, highlight capped to first lines. */
    LIGHT,
    /** Read-only windowed viewer backed by [LargeFileIndex]; nothing is loaded whole. */
    VIEWER,
}

data class OpenPolicy(
    val mode: FileMode,
    val editable: Boolean,
    val highlight: Boolean,
    val highlightMaxLines: Int,
    val lsp: Boolean,
    val outline: Boolean,
    val wordWrap: Boolean,
    val reason: String,
)

/**
 * Decides how to open a file from its size and line shape. Pure; call [sniff] for line stats.
 *  - up to 1 MB and no giant lines: NORMAL
 *  - up to 8 MB (or lines up to 200k chars): LIGHT
 *  - larger: VIEWER (read-only, windowed)
 *  - minified/one-line files: wrap off and highlight off, as one 2 MB line freezes any text widget
 */
object LargeFileStrategy {
    const val NORMAL_MAX_BYTES = 1L shl 20
    const val LIGHT_MAX_BYTES = 8L shl 20
    const val LONG_LINE = 10_000
    const val HUGE_LINE = 200_000

    data class Sniff(val sampledBytes: Int, val sampledLines: Int, val maxLineLength: Int, val binary: Boolean)

    fun sniff(file: File, sampleBytes: Int = 512 * 1024): Sniff {
        val buf = ByteArray(sampleBytes)
        val n = file.inputStream().use { it.read(buf).coerceAtLeast(0) }
        var lines = 0; var max = 0; var cur = 0; var nul = 0
        for (i in 0 until n) {
            val b = buf[i].toInt()
            if (b == 0) nul++
            if (b == 10) { lines++; if (cur > max) max = cur; cur = 0 } else cur++
        }
        if (cur > max) max = cur
        return Sniff(n, lines + if (cur > 0) 1 else 0, max, nul > 0 && nul > n / 100)
    }

    fun decide(sizeBytes: Long, maxLineLength: Int = 0, binary: Boolean = false): OpenPolicy {
        if (binary) return OpenPolicy(FileMode.VIEWER, false, false, 0, false, false, false, "binary file")
        if (sizeBytes > LIGHT_MAX_BYTES || maxLineLength > HUGE_LINE)
            return OpenPolicy(FileMode.VIEWER, false, false, 0, false, false, false,
                if (sizeBytes > LIGHT_MAX_BYTES) "file larger than ${LIGHT_MAX_BYTES shr 20} MB" else "line longer than $HUGE_LINE chars")
        val longLines = maxLineLength > LONG_LINE
        if (sizeBytes > NORMAL_MAX_BYTES || longLines)
            return OpenPolicy(FileMode.LIGHT, true, !longLines, 3000, false, false, !longLines,
                if (longLines) "very long lines (minified?)" else "file larger than ${NORMAL_MAX_BYTES shr 20} MB")
        return OpenPolicy(FileMode.NORMAL, true, true, Int.MAX_VALUE, true, true, true, "normal")
    }

    fun decide(file: File): OpenPolicy {
        val s = sniff(file)
        return decide(file.length(), s.maxLineLength, s.binary)
    }
}

/**
 * Sparse line index for huge files (every [stride] lines remembered). Memory is O(lines/stride).
 * Splits on byte 0x0A, so it is valid for UTF-8 / Latin-1 (not UTF-16). Lines are cut at [maxChars] for display.
 */
class LargeFileIndex private constructor(private val file: File, private val stride: Int, private val offsets: LongArray, val lineCount: Int) {
    companion object {
        fun build(file: File, stride: Int = 256): LargeFileIndex {
            var offs = LongArray(1024); var cnt = 0
            offs[cnt++] = 0
            var lines = 0
            var pos = 0L
            var lastByte = -1
            file.inputStream().buffered(1 shl 16).use { ins ->
                val buf = ByteArray(1 shl 16)
                while (true) {
                    val n = ins.read(buf); if (n <= 0) break
                    for (i in 0 until n) {
                        lastByte = buf[i].toInt()
                        if (lastByte == 10) {
                            lines++
                            if (lines % stride == 0) {
                                if (cnt == offs.size) offs = offs.copyOf(cnt * 2)
                                offs[cnt++] = pos + i + 1
                            }
                        }
                    }
                    pos += n
                }
            }
            val total = if (pos == 0L) 0 else if (lastByte == 10) lines else lines + 1
            return LargeFileIndex(file, stride, offs.copyOf(cnt), total)
        }
    }

    /** Read [count] lines starting at 0-based [start]. Line terminators (LF/CRLF) are stripped. */
    fun readLines(start: Int, count: Int, maxChars: Int = 2000): List<String> {
        if (start < 0 || start >= lineCount || count <= 0) return emptyList()
        val block = start / stride
        val out = ArrayList<String>()
        RandomAccessFile(file, "r").use { raf ->
            raf.seek(offsets[block])
            var line = block * stride
            val inp = java.io.BufferedInputStream(java.nio.channels.Channels.newInputStream(raf.channel), 1 shl 16)
            val sb = java.io.ByteArrayOutputStream()
            var truncated = 0
            while (out.size < count && line < lineCount) {
                val b = inp.read()
                if (b == 10 || b < 0) {
                    if (line >= start) {
                        var s = String(sb.toByteArray(), Charsets.UTF_8)
                        if (s.endsWith("\r")) s = s.dropLast(1)
                        out.add(if (s.length > maxChars) s.take(maxChars) + " …" else s)
                    }
                    sb.reset(); line++
                    if (b < 0) break
                } else if (line >= start && sb.size() < maxChars * 4) sb.write(b)
            }
        }
        return out
    }

    /** Next 0-based line >= [fromLine] containing [query] (case-insensitive); null if none. Streams, never loads the file. */
    fun find(query: String, fromLine: Int = 0, maxScanLines: Int = Int.MAX_VALUE): Int? {
        if (query.isEmpty()) return null
        var line = fromLine.coerceAtLeast(0)
        var scanned = 0
        while (line < lineCount && scanned < maxScanLines) {
            val chunk = readLines(line, 2000, 100_000)
            if (chunk.isEmpty()) return null
            for ((i, l) in chunk.withIndex()) if (l.contains(query, ignoreCase = true)) return line + i
            line += chunk.size; scanned += chunk.size
        }
        return null
    }

    /** Last [count] lines, for log tailing. */
    fun tail(count: Int, maxChars: Int = 2000): List<String> = readLines((lineCount - count).coerceAtLeast(0), count, maxChars)
}
