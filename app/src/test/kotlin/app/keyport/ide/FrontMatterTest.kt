package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FrontMatterTest {

    private val doc = "---\ntitle: Release notes\nlayout: page\n---\n\n# The chapter\n\nReal content here.\n"

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    @Test fun frontMatterIsNotDrawn() {
        val texts = items(doc).map { MdFind.plain(it) }
        assertTrue("no item may carry the metadata: $texts", texts.none { it.contains("layout") || it.contains("title:") })
        assertTrue("the real heading is drawn: $texts", texts.any { it.contains("The chapter") })
        assertTrue("the body is drawn: $texts", texts.any { it.contains("Real content here.") })
    }

    @Test fun theHeadingKeepsItsSourceLine() {
        // "---\ntitle\nlayout\n---\n\n# The chapter" - the heading is line 5, and a tap on it must jump there
        val h = items(doc).filterIsInstance<MdItem.Heading>().first { MdFind.plain(it).contains("The chapter") }
        assertEquals(5, h.line)
    }

    @Test fun aDocumentThatOpensWithARuleKeepsIt() {
        val texts = items("---\n\nabove\n\n---\n\nbelow\n").map { MdFind.plain(it) }
        assertTrue("the opening rule is still drawn: $texts", items("---\n\nabove\n\n---\n\nbelow\n").any { it is MdItem.Rule })
        assertTrue("the prose on both sides survives: $texts", texts.any { it.contains("above") } && texts.any { it.contains("below") })
    }

    @Test fun aDocumentWithoutFrontMatterIsUnchanged() {
        val plain = "# H\n\nbody\n"
        val texts = items(plain).map { MdFind.plain(it) }
        assertEquals(listOf("H", "body"), texts)
        val h = items(plain).filterIsInstance<MdItem.Heading>().first()
        assertEquals(0, h.line)
    }

    @Test fun frontMatterWithABlankLineInsideIsStillFrontMatter() {
        val src = "---\ntitle: X\n\ntags: [a]\n---\n\n# T\n"
        val texts = items(src).map { MdFind.plain(it) }
        assertTrue("metadata dropped: $texts", texts.none { it.contains("tags") })
        assertTrue("heading kept: $texts", texts.any { it.contains("T") })
    }
}
