package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: COPY THE HEADINGS - the note's outline as indented text: ATX headings in document order, two spaces per
 * level below the shallowest one present, closing hashes dropped, fenced code skipped.
 */
class MdOutlineTest {
    @Test fun theOutlineKeepsTheDocumentOrderAndIndentsByLevel() {
        val note = "# One\ntext\n## Two\n### Three\n## Four"
        assertEquals(
            "One\n  Two\n    Three\n  Four",
            MdOutline.outline(MdOutline.headings(note)!!),
        )
    }

    @Test fun theIndentIsRelativeToTheShallowestHeadingPresent() {
        val note = "## Two\n### Three"
        assertEquals("Two\n  Three", MdOutline.outline(MdOutline.headings(note)!!))
    }

    @Test fun closingHashesAndFencedHeadingsAreHandled() {
        val note = "# Title ##\n```\n# code\n```\n# Real"
        val h = MdOutline.headings(note)!!
        assertEquals(2, h.size)
        assertEquals("Title", h[0].text)
        assertEquals("Real", h[1].text)
    }

    @Test fun aNoteWithNoHeadingsIsRefused() {
        assertNull(MdOutline.headings("just prose"))
        assertNull(MdOutline.headings("#\n##   "))
        assertNull(MdOutline.headings(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy the Headings\", \"\") { copyMarkdownHeadings() }"))
        assertTrue(act.contains("\"markdown.copyHeadings\" to { copyMarkdownHeadings() }"))
        val helper = Regex("private fun copyMarkdownHeadings\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.scope != \"text.html.markdown\")"))
        assertTrue(helper.contains("MdOutline.headings(doc.content.toString())"))
        assertTrue(helper.contains("setClipboard(MdOutline.outline(headings))"))
        assertTrue(helper.contains("\"No headings in this note\""))
    }
}
