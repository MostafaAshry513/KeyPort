package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** HTML and XML were the last two languages the app colours with no breadcrumb at all. */
class SymbolOutlineMarkupTest {
    private val page = """<!DOCTYPE html>
<html>
  <head>
    <title>x</title>
  </head>
  <body>
    <!-- a comment -->
    <h1 class="t">hi</h1>
    <p>text</p>
  </body>
</html>
"""

    @Test fun anHtmlPageListsItsElements() {
        val s = SymbolOutline.extract(page, "index.html")
        assertEquals(listOf("html", "head", "title", "body", "h1", "p"), s.map { it.name })
        assertEquals(listOf(0, 1, 2, 1, 2, 2), s.map { it.level })
        assertEquals("element", s.first().kind)
    }

    @Test fun anXmlDocumentListsItsElements() {
        val doc = "<config>\n  <item id=\"a\"/>\n  <item id=\"b\"/>\n</config>\n"
        assertEquals(listOf("config", "item", "item"), SymbolOutline.extract(doc, "app.xml").map { it.name })
    }

    @Test fun aClosingTagACommentAndADoctypeAreNotElements() {
        assertTrue(SymbolOutline.extract("</div>\n<!-- x -->\n<!DOCTYPE html>\n", "a.html").isEmpty())
    }

    @Test fun theOtherMarkupExtensionIsRecognised() {
        assertEquals(listOf("p"), SymbolOutline.extract("<p>hi</p>\n", "a.htm").map { it.name })
    }
}
