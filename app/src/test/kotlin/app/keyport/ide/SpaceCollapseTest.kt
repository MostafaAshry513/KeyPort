package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COLLAPSE RUNS OF SPACES - runs of two or more spaces inside a line become one, leading whitespace is kept
 * exactly, tabs are left alone, and nothing to collapse is refused.
 */
class SpaceCollapseTest {
    @Test fun runsInsideALineBecomeOneSpace() {
        assertEquals("a b c", SpaceCollapse.collapse("a  b   c"))
        assertEquals("one. Two.", SpaceCollapse.collapse("one.  Two."))
    }

    @Test fun leadingWhitespaceIsKeptExactly() {
        assertEquals("    a b", SpaceCollapse.collapse("    a  b"))
        assertEquals("\t\ta b", SpaceCollapse.collapse("\t\ta  b"))
        assertNull("indentation alone is not a run to collapse", SpaceCollapse.collapse("    a"))
    }

    @Test fun tabsAreNotTouched() {
        assertNull("a tab between words is not a run of spaces", SpaceCollapse.collapse("a\tb"))
        assertEquals("a \tb", SpaceCollapse.collapse("a  \tb"))
    }

    @Test fun theLineStructureIsKept() {
        assertEquals("a b\nc d", SpaceCollapse.collapse("a  b\nc  d"))
    }

    @Test fun nothingToCollapseIsRefused() {
        assertNull(SpaceCollapse.collapse("a b"))
        assertNull(SpaceCollapse.collapse(""))
        assertNull(SpaceCollapse.collapse("    a\n\tb"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Collapse Runs of Spaces\", \"\") { collapseSpaces() }"))
        assertTrue(act.contains("\"edit.collapseSpaces\" to { collapseSpaces() }"))
        val helper = Regex("private fun collapseSpaces\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val start = if (selected) c.left else 0"))
        assertTrue(helper.contains("SpaceCollapse.collapse(before)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No run of spaces to collapse\""))
    }
}
