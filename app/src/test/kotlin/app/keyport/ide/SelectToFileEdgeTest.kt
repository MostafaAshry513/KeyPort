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
 * EDIT: SELECT TO START / END OF FILE - select from the caret to the document's edge, the Shift+Ctrl+Home/End a phone
 * keyboard does not have. The line break and trailing empty line are not overshot; at the edge the selection is empty.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SelectToFileEdgeTest {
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

    @Test fun selectToEndTakesEverythingAfterTheCaret() {
        val ed = editor("one\ntwo\nthree")
        ed.setSelection(1, 1)
        EditOps.selectToFileEnd(ed)
        assertEquals("wo\nthree", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun selectToStartTakesEverythingBeforeTheCaret() {
        val ed = editor("one\ntwo\nthree")
        ed.setSelection(1, 1)
        EditOps.selectToFileStart(ed)
        assertEquals("one\nt", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun aTrailingNewlineSelectsTheWholeDocumentAndTheEdgeIsEmpty() {
        val ed = editor("a\nb\n")
        ed.setSelection(0, 0)
        EditOps.selectToFileEnd(ed)
        assertEquals("a\nb\n", ed.text.substring(ed.cursor.left, ed.cursor.right))

        ed.setSelection(0, 0)
        EditOps.selectToFileStart(ed)
        assertFalse(ed.cursor.isSelected)

        ed.setSelection(2, 0)
        EditOps.selectToFileEnd(ed)
        assertFalse(ed.cursor.isSelected)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select to End of File\", \"\") { editOp { EditOps.selectToFileEnd(it) } }"))
        assertTrue(act.contains("Cmd(\"Edit: Select to Start of File\", \"\") { editOp { EditOps.selectToFileStart(it) } }"))
        assertTrue(act.contains("\"edit.selectToFileEnd\" to { editOp { EditOps.selectToFileEnd(it) } }"))
        assertTrue(act.contains("\"edit.selectToFileStart\" to { editOp { EditOps.selectToFileStart(it) } }"))
    }
}
