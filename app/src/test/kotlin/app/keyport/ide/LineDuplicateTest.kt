package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: DUPLICATE THE SELECTED LINES - the block is copied directly below itself, the plan is one replacement described
 * against the original text, the copy's range is the second half, and a range that is not a range is refused.
 */
class LineDuplicateTest {
    private fun applied(content: String, first: Int, last: Int): String? {
        val p = LineDuplicate.plan(content, first, last) ?: return null
        return content.substring(0, p.start) + p.text + content.substring(p.end)
    }

    @Test fun oneLineIsCopiedBelowItself() {
        assertEquals("a\nb\nb\nc", applied("a\nb\nc", 1, 1))
        assertEquals("a\na", applied("a", 0, 0))
    }

    @Test fun aBlockIsCopiedAsABlock() {
        assertEquals("a\nb\na\nb\nc", applied("a\nb\nc", 0, 1))
        assertEquals("x\na\nb\nc\na\nb\nc", applied("x\na\nb\nc", 1, 3))
    }

    @Test fun thePlanIsOneReplacementAgainstTheOriginalText() {
        val p = LineDuplicate.plan("a\nb\nc", 1, 1)!!
        assertEquals(2, p.start)
        assertEquals(3, p.end)
        assertEquals("b\nb", p.text)
        assertEquals("the copy is the second half", "b", p.text.substring(p.copyStart - p.start, p.copyEnd - p.start))
    }

    @Test fun aRangeThatIsNotARangeIsRefused() {
        assertNull(LineDuplicate.plan("", 0, 0))
        assertNull(LineDuplicate.plan("a\nb", 1, 0))
        assertNull(LineDuplicate.plan("a\nb", 0, 5))
        assertNull(LineDuplicate.plan("a\nb", -1, 1))
    }

    @Test fun theLastLineOfTheDocumentIsCopied() {
        assertEquals("a\nb\nb", applied("a\nb", 1, 1))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Duplicate the Selected Lines\", id = \"edit.duplicateLines\", \"\") { duplicateSelectedLines() }"))
        assertTrue(act.contains("\"edit.duplicateLines\" to { duplicateSelectedLines() }"))
        val helper = Regex("private fun duplicateSelectedLines\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("LineDuplicate.plan("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("the copy is left selected", helper.contains("setSelectionRegion("))
        assertTrue("a refused plan is said out loud", helper.contains("Nothing to duplicate"))
    }
}
