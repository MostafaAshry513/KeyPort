package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: REPLACE ALL IN SELECTION (PREVIEW) - the count the reader confirms comes from the same engine and the same
 * scope as the replace that follows, and nothing is written until the confirm row is chosen.
 */
class ReplaceInSelectionPreviewTest {
    private val opts = SearchOpts()

    @Test fun theCountIsTheNumberOfReplacementsTheApplyWillMake() {
        val scope = "foo bar foo"
        val re = ProjectReplace.compile("foo", opts)
        val r = ProjectReplace.replaceAll(scope, re, "X", opts)!!
        assertEquals("the preview counts what the apply replaces", 2, r.second)
        assertEquals("X bar X", r.first)
    }

    @Test fun aScopeWithNoMatchIsRefusedBeforeAnyConfirm() {
        assertNull(ProjectReplace.replaceAll("bar", ProjectReplace.compile("foo", opts), "X", opts))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Replace All in Selection (preview)\", \"\") { replaceInSelectionPreview() }"))
        assertTrue(act.contains("\"find.replaceInSelectionPreview\" to { replaceInSelectionPreview() }"))
    }

    @Test fun nothingIsWrittenUntilTheConfirmRowRuns() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun replaceInSelectionPreview\\(\\) \\{([\\s\\S]{0,2600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("it refuses without a selection", helper.contains("if (!c.isSelected) { say(\"find.replaceInSelectionPreview\", \"Select the text to replace in first\"); return }"))
        assertTrue("the count is computed from the same engine", helper.contains("ProjectReplace.replaceAll(scope, re, replText, o)"))
        assertTrue("the confirm row names the count", helper.contains("\"Replace \" + count + \" matches in the selection\""))
        assertTrue("and the edit lives INSIDE the confirm row", helper.indexOf("t.replace(c.left, c.right, r.first)") > helper.indexOf("PRow(if (count == 1)"))
        assertTrue("Cancel is offered second", helper.contains("PRow(\"Cancel\") { }"))
    }
}
