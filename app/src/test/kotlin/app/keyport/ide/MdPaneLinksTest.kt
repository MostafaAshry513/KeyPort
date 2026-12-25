package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** The links the pane draws, in document order, so the keyboard can walk them. */
class MdPaneLinksTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    @Test fun linksInDocumentOrder() {
        val got = MdPaneLinks.of(items("[one](https://a.io)\n\ntext [two](https://b.io)\n"))
        assertEquals(listOf("https://a.io", "https://b.io"), got)
    }

    @Test fun theSameTargetIsWalkedOnce() {
        val got = MdPaneLinks.of(items("[a](https://x.io) and [again](https://x.io)\n"))
        assertEquals(listOf("https://x.io"), got)
    }

    @Test fun linksInHeadingsCellsAndBulletsAreIncluded() {
        val got = MdPaneLinks.of(items("# [h](https://h.io)\n\n- [b](https://b.io)\n\n| [c](https://c.io) |\n| --- |\n"))
        assertEquals(listOf("https://h.io", "https://b.io", "https://c.io"), got)
    }

    @Test fun aDocumentWithNoLinksHasNone() {
        assertEquals(emptyList<String>(), MdPaneLinks.of(items("# H\n\nplain words\n")))
    }
}
