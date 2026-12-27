package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: WRAP IN CODE BLOCK - the selected text fenced off in one command, or an empty fence ready to type into.
 *
 * The pure wrapper keeps the body text exactly and does not double a trailing newline before the closing fence; the
 * handler captures the selection before replacing it, inserts in one batch edit, puts the caret after the block or on
 * the empty middle line of an empty fence, marks the document dirty and reports which action it took.
 */
class MdCodeBlockTest {
    @Test fun textIsWrappedInAFence() {
        assertEquals("```\nx = 1\n```", MdCodeBlock.wrap("x = 1"))
        assertEquals("```\nline one\nline two\n```", MdCodeBlock.wrap("line one\nline two"))
    }

    @Test fun aTrailingNewlineInTheSelectionIsNotDoubled() {
        assertEquals("```\nx = 1\n```", MdCodeBlock.wrap("x = 1\n"))
        assertEquals("```\na\nb\n```", MdCodeBlock.wrap("a\nb\n"))
    }

    @Test fun anEmptySelectionBodyMakesAnEmptyFence() {
        assertEquals("```\n\n```", MdCodeBlock.wrap(""))
    }

    @Test fun thePaletteRowAndBindableIdReachTheHandler() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("Cmd(\"Markdown: Wrap in Code Block\", \"\") { wrapMarkdownCodeBlock() }"))
        assertTrue(src.contains("\"markdown.codeBlock\" to { wrapMarkdownCodeBlock() }"))
        val handler = Regex("private fun wrapMarkdownCodeBlock\\(\\) \\{([\\s\\S]{0,1500}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("captures selection state/offsets before the edit", handler.contains("val had = c.isSelected") && handler.contains("val start = c.left") && handler.contains("val end = if (had) c.right else c.left"))
        assertTrue("wraps through the pure helper", handler.contains("MdCodeBlock.wrap(body)"))
        assertTrue("replaces the selection in one batch", handler.contains("t.replace(start, end, block)"))
        assertTrue("caret goes after the block or into the empty fence", handler.contains("val rel = if (had) block.length else 4"))
        assertTrue("marks the document dirty", handler.contains("doc.dirty = true"))
        assertTrue("reports the action", handler.contains("Wrapped selection in a code fence") && handler.contains("Inserted a code fence"))
    }
}
