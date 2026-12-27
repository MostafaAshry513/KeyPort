package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * GO: START / END OF LINE - the Home/End keys a phone keyboard lacks, moving the caret (no selection) to column 0 or
 * after the line's last character, collapsing any selection and scrolling the result into view.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MoveToLineEdgeTest {
    private val noCursorAnimation = object : CursorAnimator {
        override fun markStartPos() {}
        override fun markEndPos() {}
        override fun start() {}
        override fun cancel() {}
        override fun isRunning() = false
        override fun animatedX() = 0f
        override fun animatedY() = 0f
        override fun animatedLineHeight() = 0f
        override fun animatedLineBottom() = 0f
    }

    private fun editor(text: String): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.primaryPane = true
        ed.setCursorAnimator(noCursorAnimation)
        ed.getComponent(EditorAutoCompletion::class.java).setEnabled(false)
        ed.setTextSize(14f)
        ed.setText(text)
        act.setContentView(ed, ViewGroup.LayoutParams(800, 600))
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 800, 600)
        return ed
    }

    @Test fun lineStartAndEndLandTheCaretAtTheEdgesOfItsLogicalLine() {
        val ed = editor("alpha beta\ngamma")
        ed.setSelection(0, 3)
        EditOps.moveToLineEnd(ed)
        assertEquals(0, ed.cursor.leftLine)
        assertEquals(10, ed.cursor.leftColumn)
        assertFalse(ed.cursor.isSelected)
        EditOps.moveToLineStart(ed)
        assertEquals(0, ed.cursor.leftLine)
        assertEquals(0, ed.cursor.leftColumn)
    }

    @Test fun theSecondLineUsesItsOwnLength() {
        val ed = editor("alpha beta\ngamma delta")
        ed.setSelection(1, 2)
        EditOps.moveToLineEnd(ed)
        assertEquals(1, ed.cursor.leftLine)
        assertEquals(11, ed.cursor.leftColumn)
        EditOps.moveToLineStart(ed)
        assertEquals(1, ed.cursor.leftLine)
        assertEquals(0, ed.cursor.leftColumn)
    }

    @Test fun aSelectionIsCollapsedAtTheTargetEdge() {
        val ed = editor("alpha beta")
        ed.setSelectionRegion(0, 1, 0, 4)
        EditOps.moveToLineEnd(ed)
        assertEquals(10, ed.cursor.leftColumn)
        assertFalse(ed.cursor.isSelected)
        ed.setSelectionRegion(0, 1, 0, 4)
        EditOps.moveToLineStart(ed)
        assertEquals(0, ed.cursor.leftColumn)
        assertFalse(ed.cursor.isSelected)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Go to Start of Line\", \"\") { editOp { EditOps.moveToLineStart(it) } }"))
        assertTrue(act.contains("Cmd(\"Go: Go to End of Line\", \"\") { editOp { EditOps.moveToLineEnd(it) } }"))
        assertTrue(act.contains("\"go.lineStart\" to { editOp { EditOps.moveToLineStart(it) } }"))
        assertTrue(act.contains("\"go.lineEnd\" to { editOp { EditOps.moveToLineEnd(it) } }"))
    }
}
