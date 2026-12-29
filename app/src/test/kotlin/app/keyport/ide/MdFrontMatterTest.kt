package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The top of a document that carries metadata: what the parse drops, and what it must still read as a document.
 *
 * Every case here is a document the parser used to get wrong in a way nobody could see from the pane alone - the YAML
 * arrived as a heading, and the readers that build from the parser's heading list (contents, anchors, heading rename)
 * inherited it.
 */
class MdFrontMatterTest {

    private val note = "---\ntitle: Note\ntags: [a, b]\n---\n# Heading\nbody\n"

    @Test fun theBlockIsNotABlock() {
        val blocks = Markdown.parse(note)
        val headings = blocks.filterIsInstance<MdBlock.Heading>()
        assertEquals("one heading, the one the author wrote", 1, headings.size)
        assertEquals("Heading", Markdown.plainText(headings[0].spans))
        assertFalse("no rule where the opener was", blocks.any { it is MdBlock.ThematicBreak })
    }

    @Test fun theContentsWriterNeverSeesIt() {
        val headings = Markdown.parse(note).filterIsInstance<MdBlock.Heading>().map { it.level to Markdown.plainText(it.spans) }
        assertEquals("- [Heading](#heading)\n", MdToc.list(headings))
    }

    @Test fun theAnchorTableNeverSeesIt() {
        val headings = Markdown.parse(note).filterIsInstance<MdBlock.Heading>().map { Markdown.plainText(it.spans) }
        assertEquals(listOf("heading"), MdAnchors.anchors(headings))
        val items = MdFlatten.display(Markdown.parse(note), null)
        assertEquals("the slug the YAML used to register is not an anchor", -1, MdAnchors.find(items, "title-note-tags-a-b"))
        assertEquals(0, MdAnchors.find(items, "heading"))
    }

    @Test fun renamingAHeadingInANoteWithFrontMatterRewritesItsLinks() {
        // Before the block was dropped, the phantom heading sat at index 0 of the parsed list while the heading rename
        // mapped a source line onto that list by index, so this call refused: "this heading is not one the parser placed".
        val src = "---\ntitle: Note\n---\n\n## First part\n\nsee [it](#first-part)\n"
        val r = MdHeadingRename.rename(src, 4, "First part renamed")
        assertTrue("refused: ${r.reason}", r.changed)
        assertTrue(r.text, r.text.contains("see [it](#first-part-renamed)"))
        assertTrue(r.text, r.text.startsWith("---\ntitle: Note\n---\n"))
    }

    @Test fun aTaskLineStillNamesItsLineInTheFile() {
        // The block is counted, not trimmed: line numbers keep pointing at the file the reader is editing.
        val src = "---\ntitle: Note\ntags: [a, b]\n---\n# Heading\n\n- [ ] task\n"
        val list = Markdown.parse(src).filterIsInstance<MdBlock.ListBlock>().single()
        assertEquals(6, list.items[0].line)
    }

    @Test fun aRuleAtTheTopIsStillARule() {
        // No closer anywhere, so the opener is the thematic break the author drew.
        val blocks = Markdown.parse("---\n\ntext\n")
        assertTrue(blocks.first() is MdBlock.ThematicBreak)
        assertEquals("text", Markdown.plainText((blocks.last() as MdBlock.Paragraph).spans))
    }

    @Test fun anUnclosedDelimiterIsReadAsTheDocumentItIs() {
        // The case that breaks a parser looking for a closer: opener, one line, end of file.
        val blocks = Markdown.parse("---\ntitle: Note\n")
        assertTrue("the opener is a rule", blocks.first() is MdBlock.ThematicBreak)
        assertEquals("the line after it is a paragraph", 1, blocks.filterIsInstance<MdBlock.Paragraph>().size)
        assertEquals("title: Note", Markdown.plainText(blocks.filterIsInstance<MdBlock.Paragraph>()[0].spans))
    }

    @Test fun aSetextHeadingIsStillAHeading() {
        val blocks = Markdown.parse("Title\n---\n")
        val h = blocks.filterIsInstance<MdBlock.Heading>().single()
        assertEquals("`---` underlines a level two heading; `===` is the level one", 2, h.level)
        assertEquals("Title", Markdown.plainText(h.spans))
    }

    @Test fun aRuleFurtherDownIsNotMetadata() {
        val blocks = Markdown.parse("a\n\n---\n\nb\n")
        assertEquals(1, blocks.filterIsInstance<MdBlock.ThematicBreak>().size)
        assertEquals(2, blocks.filterIsInstance<MdBlock.Paragraph>().size)
    }

    @Test fun theBlockIsBoundedSoTwoRulesCannotEatADocument() {
        // Opener, 70 lines, closer: the closer is past the bound, so this is a rule and 70 lines of text.
        val body = (1..70).joinToString("\n") { "line $it" }
        val blocks = Markdown.parse("---\n$body\n---\nend\n")
        assertTrue(blocks.first() is MdBlock.ThematicBreak)
        assertTrue("the text after the opener survives", blocks.any { it is MdBlock.Paragraph })
    }

    @Test fun theCountItself() {
        assertEquals(4, MdFrontMatter.count(listOf("---", "title: Note", "tags: [a, b]", "---", "# Heading")))
        assertEquals(0, MdFrontMatter.count(listOf("---", "title: Note")))
        assertEquals(0, MdFrontMatter.count(listOf("", "---", "x", "---")))
        assertEquals("an opener and a closer with nothing between is an empty block", 2, MdFrontMatter.count(listOf("---", "---", "x")))
        assertEquals(0, MdFrontMatter.count(listOf("---")))
    }
    @Test fun aTitleInTheFrontMatterIsRead() {
        assertEquals("Weekly review", MdFrontMatter.title(listOf("---", "title: Weekly review", "tags: [a]", "---", "# x")))
        assertEquals("Quoted name", MdFrontMatter.title(listOf("---", "title: \"Quoted name\"", "---")))
        assertEquals("Single quoted", MdFrontMatter.title(listOf("---", "title: 'Single quoted'", "---")))
    }

    @Test fun aNestedTitleBelongsToItsParent() {
        // Only a top-level key names the document; an indented one belongs to the mapping above it.
        assertEquals(null, MdFrontMatter.title(listOf("---", "meta:", "  title: not the document's", "---")))
    }

    @Test fun aTitleThatIsNotAScalarIsRefused() {
        assertEquals(null, MdFrontMatter.title(listOf("---", "title: [a, b]", "---")))
        assertEquals(null, MdFrontMatter.title(listOf("---", "title:", "---")))
    }

    @Test fun noFrontMatterMeansNoTitle() {
        assertEquals(null, MdFrontMatter.title(listOf("# Heading", "body")))
    }

}
