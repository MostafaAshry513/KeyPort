package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: INSERT LINK - the text between the brackets and the destination shaped by a pure helper.
 *
 * The label is the selected text when there is one, with newlines folded and brackets escaped; an empty label becomes
 * "link text"; a destination with whitespace gets the CommonMark angle-bracket form when that is safe; an empty URL
 * is refused. The command replaces the selection with the link, puts the caret after it, marks the document dirty and
 * reports what was inserted.
 */
class MdInlineTest {
    @Test fun aPlainLabelAndUrlMakeAnInlineLink() {
        assertEquals("[docs](https://example.com)", MdInline.link("docs", "https://example.com"))
        assertEquals("[docs](https://example.com)", MdInline.link("docs", "  https://example.com \n"))
    }

    @Test fun anEmptyLabelBecomesLinkText() {
        assertEquals("[link text](https://example.com)", MdInline.link("", "https://example.com"))
        assertEquals("[link text](https://example.com)", MdInline.link("   \n ", "https://example.com"))
    }

    @Test fun labelNewlinesFoldAndBracketsAreEscaped() {
        assertEquals("[a \\[b\\] c](u)", MdInline.link("a [b]\nc", "u"))
    }

    @Test fun whitespaceInTheDestinationUsesAngleBracketsOnlyWhenSafe() {
        assertEquals("[x](<a b>)", MdInline.link("x", "a b"))
        assertEquals("[x](<a\tb>)", MdInline.link("x", "a\tb"))
        // '<' or '>' in the destination cannot be wrapped safely, so it is left as typed rather than mangled.
        assertEquals("[x](a>b c)", MdInline.link("x", "a>b c"))
    }

    @Test fun anEmptyUrlIsRefused() {
        assertNull(MdInline.link("label", ""))
        assertNull(MdInline.link("label", "  \n"))
    }

    @Test fun thePaletteRowAndBindableIdReachTheCommand() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("Cmd(\"Markdown: Insert Link...\", \"\") { insertMarkdownLink() }"))
        assertTrue(src.contains("\"markdown.insertLink\" to { insertMarkdownLink() }"))
        val handler = Regex("private fun insertMarkdownLink\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("captures the selection as label", handler.contains("val label = if (c.isSelected) ed.text.subSequence(start, end).toString() else \"\""))
        assertTrue("shapes through the pure helper", handler.contains("MdInline.link(label, url)"))
        assertTrue("replaces the selection in one batch", handler.contains("t.replace(start, end, link)"))
        assertTrue("caret after the link", handler.contains("t.indexer.getCharPosition(start + link.length)"))
        assertTrue("marks the document dirty", handler.contains("doc.dirty = true"))
        assertTrue("refuses an empty url out loud", handler.contains("say(\"markdown.insertLink\", \"Enter a URL for the link\")"))
    }

    @Test fun anImageUsesTheSameGrammarWithABangAndAnImageFallback() {
        assertEquals("![shot](img/a.png)", MdInline.image("shot", "img/a.png"))
        assertEquals("![image](img/a.png)", MdInline.image("", "img/a.png"))
        assertEquals("![a \\[b\\]](u)", MdInline.image("a [b]", "u"))
        assertEquals("![x](<a b>)", MdInline.image("x", "a b"))
        assertNull(MdInline.image("x", "   "))
        // The link fallback is still its own word, not image's.
        assertEquals("[link text](u)", MdInline.link("", "u"))
    }

    @Test fun theImagePaletteRowAndBindableIdReachTheCommand() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("Cmd(\"Markdown: Insert Image...\", \"\") { insertMarkdownImage() }"))
        assertTrue(src.contains("\"markdown.insertImage\" to { insertMarkdownImage() }"))
        val handler = Regex("private fun insertMarkdownImage\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("captures the selection as alt", handler.contains("val alt = if (c.isSelected) ed.text.subSequence(start, end).toString() else \"\""))
        assertTrue("shapes through the pure helper", handler.contains("MdInline.image(alt, url)"))
        assertTrue("replaces the selection in one batch", handler.contains("t.replace(start, end, image)"))
        assertTrue("caret after the image", handler.contains("t.indexer.getCharPosition(start + image.length)"))
        assertTrue("marks the document dirty", handler.contains("doc.dirty = true"))
        assertTrue("refuses an empty path out loud", handler.contains("say(\"markdown.insertImage\", \"Enter a path or URL for the image\")"))
    }

}
