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
        // The strings and cuts are Dev D's CASES.md verbatim, so the cases here and the cases in the review are the
        // same five documents and not a paraphrase of them.
        agree("list-def-in-head", "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n", 2)
        agree("list-def-in-head-plus-unrelated-def", "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n\n[x]: /X\n", 2)
        agree("quote-def-in-head", "> [y]: /B\n\nsee [a][y]\n\n[y]: /A\n", 2)
        agree("shortcut-link", "- [y]: /B\n\nsee [y]\n\n[y]: /A\n", 2)
        agree("link-then-paragraph", "- [y]: /B\n\nsee [a][y]\n\nmid\n\n[y]: /A\n", 3)
    }

    private fun pin(tag: String, doc: String, cut: Int, expected: String) {
        val head = Markdown.parseHead(doc, cut)
        val tail = Markdown.parseTail(head)
        assertEquals("$tag: head+tail must be the shipped renderer's output", expected, (tail.headBlocks + tail.blocks).toString())
        assertEquals("$tag: the single pass must be the same shipped output", expected, Markdown.parse(doc).toString())
    }

    /**
     * The five cases against the exact strings this renderer ships, not only against each other. Agreement alone would
     * stay green if both sides drifted together, and a test written from prose can assert the wrong direction.
     *
     * The link resolves to /A in all five, which is what `parse` and therefore the shipped app already do: with a
     * line-start definition below the cut, the single pass pre-collects definitions and the nested one loses. By
     * CommonMark the nested definition is document-wide and the first definition in document order wins, so /B is the
     * spec answer and /A is a divergence main has always had. This fix is behaviour-neutral: it makes head+tail agree
     * with what the app ships today. Making `parse` itself spec-correct would flip this output in the shipped app and
     * is its own decision and its own measurement, not part of this change.
     */
    @Test
    fun theNamedCasesPinTheShippedOutput() {
        pin(
            "list-def-in-head", "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n", 2,
            "[ListBlock(ordered=false, start=1, tight=true, items=[MdListItem(blocks=[], checked=null)]), " +
                "Paragraph(spans=[Text(text=see ), Link(children=[Text(text=a)], url=/A, title=null)])]"
        )
        pin(
            "list-def-in-head-plus-unrelated-def", "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n\n[x]: /X\n", 2,
            "[ListBlock(ordered=false, start=1, tight=true, items=[MdListItem(blocks=[], checked=null)]), " +
                "Paragraph(spans=[Text(text=see ), Link(children=[Text(text=a)], url=/A, title=null)])]"
        )
        pin(
            "quote-def-in-head", "> [y]: /B\n\nsee [a][y]\n\n[y]: /A\n", 2,
            "[BlockQuote(blocks=[]), " +
                "Paragraph(spans=[Text(text=see ), Link(children=[Text(text=a)], url=/A, title=null)])]"
        )
        pin(
            "shortcut-link", "- [y]: /B\n\nsee [y]\n\n[y]: /A\n", 2,
            "[ListBlock(ordered=false, start=1, tight=true, items=[MdListItem(blocks=[], checked=null)]), " +
                "Paragraph(spans=[Text(text=see ), Link(children=[Text(text=y)], url=/A, title=null)])]"
        )
        pin(
            "link-then-paragraph", "- [y]: /B\n\nsee [a][y]\n\nmid\n\n[y]: /A\n", 3,
            "[ListBlock(ordered=false, start=1, tight=true, items=[MdListItem(blocks=[], checked=null)]), " +
                "Paragraph(spans=[Text(text=see ), Link(children=[Text(text=a)], url=/A, title=null)]), " +
                "Paragraph(spans=[Text(text=mid)])]"
        )
    }

    /**
     * parseHead resets the state it carries, so an instance used for more than one document behaves like a fresh one.
     * Without that reset the second document would inherit the first one's reference table, which is the same class of
     * defect as the unsound skip: state that lives in an instance and is nobody's job to clear.
     */
    @Test
    fun aReusedParserStartsClean() {
        val first = "- [y]: /B\n\nsee [a][y]\n\n[y]: /A\n"
        val second = "see [a][y]\n\n[y]: /C\n"
        val reused = MarkdownParser()
        reused.parseHead(first, 2)
        val afterFirst = reused.parseHead(second, 2)
        val fresh = MarkdownParser().parseHead(second, 2)
        assertEquals(
            "a reused instance must parse the second document like a fresh one",
            fresh.blocks.toString() + "|" + fresh.nextIndex,
            afterFirst.blocks.toString() + "|" + afterFirst.nextIndex
        )
        assertEquals(
            "the head's reference table must hold only the second document's definitions",
            HashMap(fresh.refs),
            HashMap(afterFirst.refs)
        )
    }

    @Test
    fun theFuzzAgreesWithOnePass() {
        val rnd = Random(11)
        // Case-differing labels are here on purpose: the definition side and the lookup side do not agree on casing
        // in this parser, so a key that resolves only one way is a shape worth generating.
        val keys = listOf("a", "y", "ref", "x1", "B", "Y", "Ref")
        val targets = listOf("/A", "/B", "https://x.test/p", "/A 'title'", "/B \"T\"")
        val carriers = listOf("- ", "* ", "> ", "1. ", "  - ", "  > ")
        val linkForms = listOf("see [a][%s]", "see [%s]", "see ![alt][%s]", "see ![alt]", "see [a][%s] and [%s]")
        var bad = 0
        var n = 0
        repeat(6000) {
            val k = keys[rnd.nextInt(keys.size)]
            val headTarget = targets[rnd.nextInt(targets.size)]
            val tailTarget = targets[rnd.nextInt(targets.size)]
            val carrier = carriers[rnd.nextInt(carriers.size)]
            val form = linkForms[rnd.nextInt(linkForms.size)]
            val link = if (form.count { it == '%' } == 2) form.format(k, k) else form.format(k)
            val blocks = ArrayList<String>()
            if (rnd.nextBoolean()) blocks.add("intro")
            blocks.add(carrier + "[$k]: " + headTarget)
            // every third document gives the container a second block of its own, so the cut can fall between the
            // definition and the link rather than always after both
            if (rnd.nextInt(3) == 0) blocks.add(carrier.trimEnd() + "\n  second paragraph of the container")
            blocks.add(link)
            if (rnd.nextBoolean()) blocks.add("middle")
            blocks.add("[$k]: " + tailTarget)
            blocks.add("[x]: /X")
            val cut = 2 + rnd.nextInt(3)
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
