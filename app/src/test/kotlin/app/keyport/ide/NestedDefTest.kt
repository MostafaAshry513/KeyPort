package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random

/**
 * The shape that made skipping the head re-read unsound: a definition carried by a list item or a blockquote inside
 * the head, and a line-start definition for the same key below the cut, with the link between them.
 *
 * MarkdownHeadParseTest does not generate this shape, which is why it stayed green while 4,449 of 6,000 fuzz documents
 * diverged. The five named cases are here as well as the fuzz, because a fix that only satisfies a generator is how a
 * shape comes back.
 */
class NestedDefTest {

    private fun agree(tag: String, doc: String, cut: Int) {
        val one = Markdown.parse(doc)
        val head = Markdown.parseHead(doc, cut)
        val tail = Markdown.parseTail(head)
        assertEquals("$tag: head+tail must equal one pass", one.toString(), (tail.headBlocks + tail.blocks).toString())
    }

    @Test
    fun theNamedCasesAgreeWithOnePass() {
        agree("list def in head", "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n", 2)
        agree("list def in head plus another key", "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n\n[x]: /X\n", 2)
        agree("quote def in head", "> [y]: /B\n\nsee [a][y]\n\n[y]: /A\n", 2)
        agree("shortcut link", "- [y]: /B\n\nsee [y]\n\n[y]: /A\n", 2)
        agree("link before the def", "- [y]: /B\n\nsee [a][y]\n\nmid\n\n[y]: /A\n", 3)
    }

    @Test
    fun theFuzzAgreesWithOnePass() {
        val rnd = Random(11)
        val keys = listOf("a", "y", "ref", "x1", "B")
        val targets = listOf("/A", "/B", "https://x.test/p", "/A 'title'")
        val carriers = listOf("- ", "* ", "> ", "1. ", "  - ", "  > ")
        var bad = 0
        var n = 0
        repeat(6000) {
            val k = keys[rnd.nextInt(keys.size)]
            val headTarget = targets[rnd.nextInt(targets.size)]
            val tailTarget = targets[rnd.nextInt(targets.size)]
            val carrier = carriers[rnd.nextInt(carriers.size)]
            val blocks = ArrayList<String>()
            if (rnd.nextBoolean()) blocks.add("intro")
            blocks.add(carrier + "[$k]: " + headTarget)
            blocks.add(if (rnd.nextBoolean()) "see [a][$k]" else "see [$k]")
            if (rnd.nextBoolean()) blocks.add("middle")
            blocks.add("[$k]: " + tailTarget)
            blocks.add("[x]: /X")
            val cut = if (blocks.size > 4) 3 else 2
            val doc = blocks.joinToString("\n\n") + "\n"
            val one = Markdown.parse(doc)
            val head = Markdown.parseHead(doc, cut)
            val tail = Markdown.parseTail(head)
            n++
            if (one.toString() != (tail.headBlocks + tail.blocks).toString()) {
                bad++
                if (bad <= 3) println("DIVERGES cut=$cut doc=${doc.replace("\n", "\\n")}")
            }
        }
        println("NestedDefFuzz: $n docs, $bad divergent")
        assertTrue("$bad of $n documents diverge between one pass and head+tail", bad == 0)
    }
}
