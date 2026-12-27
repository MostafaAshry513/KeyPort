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
 * EDIT: SELECT TO END / START OF LINE - the Shift+End / Shift+Home a phone keyboard does not have, replacing dragging
 * a selection handle to the edge of a long line. The selection runs from the caret to the line edge and never includes
 * the line break; at the edge it is empty and the text is unchanged.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SelectToLineEdgeTest {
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

    @Test fun selectToEndTakesTheRestOfTheCaretLineWithoutTheBreak() {
        val ed = editor("alpha beta\ngamma delta\n")
        ed.setSelection(0, 5)
        EditOps.selectToLineEnd(ed)
        assertEquals(" beta", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertEquals("alpha beta\ngamma delta\n", ed.text.toString())
    }

    @Test fun selectToStartTakesThePartOfTheLineBeforeTheCaret() {
        val ed = editor("alpha beta\ngamma delta\n")
        ed.setSelection(1, 5)
        EditOps.selectToLineStart(ed)
        assertEquals("gamma", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun atTheLineEdgeTheSelectionIsEmpty() {
        val ed = editor("alpha\nbeta\n")
        ed.setSelection(0, 5)
        EditOps.selectToLineEnd(ed)
        assertFalse("nothing after the caret on this line", ed.cursor.isSelected)

        ed.setSelection(1, 0)
        EditOps.selectToLineStart(ed)
        assertFalse("nothing before the caret on this line", ed.cursor.isSelected)
    }

    @Test fun theLineBreakIsNotSelected() {
        val ed = editor("one\ntwo\n")
        ed.setSelection(0, 1)
        EditOps.selectToLineEnd(ed)
        assertEquals("ne", ed.text.substring(ed.cursor.left, ed.cursor.right))
        // the selected text does not include the newline at offset 3
        assertEquals(3, ed.cursor.right)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select to End of Line\", \"\") { editOp { EditOps.selectToLineEnd(it) } }"))
        assertTrue(act.contains("Cmd(\"Edit: Select to Start of Line\", \"\") { editOp { EditOps.selectToLineStart(it) } }"))
        assertTrue(act.contains("\"edit.selectToLineEnd\" to { editOp { EditOps.selectToLineEnd(it) } }"))
        assertTrue(act.contains("\"edit.selectToLineStart\" to { editOp { EditOps.selectToLineStart(it) } }"))
    }
}
