package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SORT LINES BY LENGTH DESCENDING - the direction the palette was missing, wired to the same sort with a flag so the
 * two commands cannot disagree about what a line's length is.
 */
class SortLengthDescTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort Lines by Length Descending\", id = \"edit.sortLengthDesc\", \"\") { editOp { EditOps.sortLinesByLength(it, true) } }"))
        assertTrue(act.contains("\"edit.sortLengthDesc\" to { editOp { EditOps.sortLinesByLength(it, true) } }"))
        assertTrue("the ascending command keeps its own id", act.contains("\"edit.sortLength\" to { editOp { EditOps.sortLinesByLength(it) } }"))
    }

    @Test fun theTwoDirectionsShareOneSort() {
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue("the one-argument form delegates", ops.contains("fun sortLinesByLength(ed: CodeEditor) = sortLinesByLength(ed, false)"))
        assertTrue("the flag picks the comparator", ops.contains("if (desc) lines.sortedByDescending { it.length } else lines.sortedBy { it.length }"))
    }
}
