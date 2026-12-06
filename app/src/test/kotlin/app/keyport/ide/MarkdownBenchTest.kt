package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * JVM benchmark, no emulator: what does the head split cost in parse time alone?
 *
 * The device pair (run 47601896741) showed the split reaching first paint in 52 ms against 464 ms for one pass, but
 * the full document in 698 ms against 464 ms, with the tail parse alone at 656 ms for the same 13,660 items that one
 * pass parses in 458 ms. This separates the two possible causes on the JVM: the split being inherently more work, or
 * the tail paying for contention with first paint on the device. It builds the same 700,103-byte, 13,660-item
 * document preview_rows.sh writes as tail.md, so the numbers are comparable in shape to the device run.
 *
 * Prints one BENCH line with medians. It asserts only that both paths produce the same blocks, so a slower split can
 * never turn this into a red build.
 */
class MarkdownBenchTest {

    private fun fixture(): String {
        val sb = StringBuilder("# Tail Title\n")
        var j = 0
        while (sb.length < 700000) {
            j++
            sb.append("\n## Tail Section $j\n\nParagraph $j with **bold** text and `code` and a [link](http://x.test/t$j).\n")
        }
        sb.append("\nEND-OF-DOCUMENT-MARKER\n")
        return sb.toString()
    }

    @Test
    fun bench() {
        val src = fixture()
        val headCut = 60

        // Warm up both paths on the same document so the first run's class loading and JIT do not land in the median.
        repeat(3) {
            Markdown.parse(src)
            Markdown.parseTail(Markdown.parseHead(src, headCut))
        }

        // Interleaved, not one path then the other: measured in blocks, the second path runs on a hotter JIT and looks
        // faster for that reason alone. Alternating gives both paths the same warm-up progression.
        val fullTimes = ArrayList<Double>(7)
        val headTimes = ArrayList<Double>(7)
        val tailTimes = ArrayList<Double>(7)
        var fullBlocks = 0
        var splitBlocks = 0
        repeat(7) {
            var t0 = System.nanoTime()
            fullBlocks = Markdown.parse(src).size
            fullTimes.add((System.nanoTime() - t0) / 1_000_000.0)

            t0 = System.nanoTime()
            val h = Markdown.parseHead(src, headCut)
            headTimes.add((System.nanoTime() - t0) / 1_000_000.0)

            t0 = System.nanoTime()
            val t = Markdown.parseTail(h)
            tailTimes.add((System.nanoTime() - t0) / 1_000_000.0)
            splitBlocks = t.headBlocks.size + t.blocks.size
        }
        fullTimes.sort(); headTimes.sort(); tailTimes.sort()
        val fullMs = fullTimes[fullTimes.size / 2]
        val headMs = headTimes[headTimes.size / 2]
        val tailMs = tailTimes[tailTimes.size / 2]
        val splitMs = headMs + tailMs

        // The split must still describe the same document, or the timing means nothing.
        assertEquals("split produces the same block count as one pass", fullBlocks, splitBlocks)

        // The parentheses matter: `.format` binds to the literal it is attached to, so without them it applies to the
        // last fragment only and the line prints its placeholders instead of the numbers, which is exactly what the
        // 47607429309 run did.
        println(
            ("BENCH bytes=${src.length} blocks=$fullBlocks head_cut=$headCut " +
                "full_median_ms=%.1f head_median_ms=%.1f tail_only_ms=%.1f split_median_ms=%.1f split_over_full=%.2f " +
                "(interleaved, medians of 7, head and tail timed separately)")
                .format(fullMs, headMs, tailMs, splitMs, splitMs / fullMs)
        )
    }
}
