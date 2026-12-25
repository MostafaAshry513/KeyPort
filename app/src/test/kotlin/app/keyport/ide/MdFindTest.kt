package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Find inside the preview: which drawn items contain the query.
 *
 * The pane is a list of items, not a text buffer, so this is the whole of the matching. It reads what the reader sees
 * (the item's own text, not the markdown), it is case-insensitive, and an empty query matches nothing rather than
 * everything - a strip that said "12 matches" before a key was pressed would be lying about the document.
 */
class MdFindTest {

    private val doc = listOf(
        "# Setup",
        "",
        "Run the command below.",
        "",
        "```",
        "make install",
        "```",
        "",
        "## Notes",
        "",
        "- [ ] check the install log",
    ).joinToString("\n")

    private fun items() = MdFlatten.display(Markdown.parse(doc), null)

    @Test fun findsTheItemsThatCarryTheText() {
        val hits = MdFind.matches(items(), "install")
        assertEquals(2, hits.size)                       // the code block and the task item
        assertEquals("make install", MdFind.plain(items()[hits[0]]))
    }

    @Test fun isCaseInsensitiveAndTrimsTheQuery() {
        assertEquals(MdFind.matches(items(), "install"), MdFind.matches(items(), "  INSTALL "))
    }

    @Test fun anEmptyQueryMatchesNothing() {
        assertTrue(MdFind.matches(items(), "").isEmpty())
        assertTrue(MdFind.matches(items(), "   ").isEmpty())
    }

    @Test fun aQueryThatIsNotThereMatchesNothing() {
        assertTrue(MdFind.matches(items(), "kubernetes").isEmpty())
    }

    @Test fun theSearchReadsTheRenderedTextNotTheMarkdownSource() {
        // "## Notes" is a heading in the source; the reader sees "Notes", so a search for "##" must find nothing
        assertTrue(MdFind.matches(items(), "##").isEmpty())
    }
}
