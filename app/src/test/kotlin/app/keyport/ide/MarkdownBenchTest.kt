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

    private fun medianMs(runs: Int, body: () -> Int): Pair<Double, Int> {
        val times = ArrayList<Double>(runs)
        var out = 0
        for (i in 0 until runs) {
            val t0 = System.nanoTime()
            out = body()
            times.add((System.nanoTime() - t0) / 1_000_000.0)
        }
        times.sort()
        return times[times.size / 2] to out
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

        val (fullMs, fullBlocks) = medianMs(7) { Markdown.parse(src).size }
        val (headMs, headBlocks) = medianMs(7) { Markdown.parseHead(src, headCut).blocks.size }
        val (splitMs, splitBlocks) = medianMs(7) {
            val h = Markdown.parseHead(src, headCut)
            val t = Markdown.parseTail(h)
            t.headBlocks.size + t.blocks.size
        }

        // The split must still describe the same document, or the timing means nothing.
        assertEquals("split produces the same block count as one pass", fullBlocks, splitBlocks)

        println(
            "BENCH bytes=${src.length} blocks=$fullBlocks head_cut=$headCut " +
                "full_median_ms=%.1f head_median_ms=%.1f split_median_ms=%.1f tail_only_ms=%.1f split_over_full=%.2f"
                    .format(fullMs, headMs, splitMs, splitMs - headMs, splitMs / fullMs)
        )
    }
}
