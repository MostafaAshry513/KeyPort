package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: COPY AS A QUOTE - every line prefixed `> `, blank lines left blank (a `>` alone breaks the block), indentation
 * inside a quoted line kept, and text with nothing in it refused.
 */
class QuoteTextTest {
    @Test fun everyLineIsPrefixed() {
        assertEquals("> a\n> b", QuoteText.format("a\nb"))
        assertEquals("> a\n\n> b", QuoteText.format("a\n\nb"))
        assertEquals(">   indented", QuoteText.format("  indented"))
    }

    @Test fun aTrailingNewlineSurvives() {
        assertEquals("> a\n", QuoteText.format("a\n"))
    }

    @Test fun nothingToQuoteIsRefused() {
        assertNull(QuoteText.format(""))
        assertNull(QuoteText.format("\n\n"))
        assertNull(QuoteText.format("   \n\t"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy as a Quote\", \"\") { copyMarkdownQuote() }"))
        assertTrue(act.contains("\"markdown.copyQuote\" to { copyMarkdownQuote() }"))
        val helper = Regex("private fun copyMarkdownQuote\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val source = if (c != null && c.isSelected) doc.content.substring(c.left, c.right) else doc.content.toString()"))
        assertTrue(helper.contains("QuoteText.format(source)"))
        assertTrue(helper.contains("setClipboard(out)"))
        assertTrue(helper.contains("\"Nothing to quote\""))
    }
}
