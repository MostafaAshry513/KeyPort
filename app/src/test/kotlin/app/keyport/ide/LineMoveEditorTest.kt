package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * MOVING LINES IN A REAL EDITOR: two carets on separate lines, and the caret following the text it was on.
 *
 * The pure plan is tested in LineMoveTest; this is the half that applies it - one replacement, then each caret put back on the line
 * its text went to (and the column clamped to that line's length), so a second press moves the same text again rather than whatever
 * is now under the old line number.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class LineMoveEditorTest {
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
        ed.measure(View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 800, 600)
        return ed
    }

    @Test fun twoCaretsMoveTheirOwnLinesAndStayOnThem() {
        val ed = editor("a\nb\nc\nd\n")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(4))                 // line two ("c")
        assertTrue(ed.moveLinesAll(down = true))
        assertEquals("b\na\nd\nc\n", ed.text.toString())
        assertEquals("the primary is still on a", 1, ed.cursor.leftLine)
        assertEquals(listOf(3), ed.extras.map { it.start }.map { ed.text.indexer.getCharPosition(it).line })
        // A second press moves the same text again, because the carets followed it.
        assertTrue(ed.moveLinesAll(down = false))
        assertEquals("a\nb\nc\nd\n", ed.text.toString())
        assertEquals(0, ed.cursor.leftLine)
    }

    @Test fun theLastLineCannotMoveDownAndSaysSo() {
        val ed = editor("a\nb\n")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(2))                 // the last real line, "b"
        // "b" is the last line, so the block cannot move down; the editor refuses instead of doing nothing quietly.
        var reason = ""
        ed.onCaretRefused = { reason = it }
        assertFalse(ed.moveLinesAll(down = true))
        assertEquals("The last line cannot move down", reason)
        assertEquals("a\nb\n", ed.text.toString())
    }
}
