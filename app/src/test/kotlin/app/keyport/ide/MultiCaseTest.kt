package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * CASE TRANSFORMS AT EVERY CARET - the Edit: Transform Uppercase/Lowercase, Toggle Case and Capitalize Each Word
 * commands used the primary cursor only when extra carets existed. With extras, each caret transforms its selection or
 * the word under it, overlapping words merge to one rep, the edit is one undo step, and single-caret behaviour is
 * unchanged (the existing EditOps single-caret helpers still run).
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MultiCaseTest {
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

    @Test fun uppercaseChangesTheWordAtEveryCaretAndOneUndoRestoresBoth() {
        val ed = editor("one two three")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(4))
        assertEquals("an extra caret exists", 1, ed.extras.size)
        assertEquals("extra at offset 4", 4, ed.extras[0].start)
        EditOps.changeCase(ed, true)
        assertEquals("ONE TWO three", ed.text.toString())
        ed.undo()
        assertEquals("one two three", ed.text.toString())
    }

    @Test fun lowercaseToggleAndCapitalizeAllActAtEveryCaret() {
        val lower = editor("ONE TWO")
        lower.setSelection(0, 0)
        lower.toggleCaret(4)
        EditOps.changeCase(lower, false)
        assertEquals("one two", lower.text.toString())

        val toggle = editor("Hello World")
        toggle.setSelection(0, 0)
        toggle.toggleCaret(6)
        EditOps.toggleCase(toggle)
        assertEquals("hELLO wORLD", toggle.text.toString())

        val cap = editor("hello world")
        cap.setSelection(0, 0)
        cap.toggleCaret(6)
        EditOps.capitalizeWords(cap)
        assertEquals("Hello World", cap.text.toString())
    }

    @Test fun aCaretAtTheStartOfAWordTakesThatWordNotThePreviousOne() {
        assertEquals(6 to 10, MultiOps.wordAt("alpha beta", 6))
        assertEquals(0 to 5, MultiOps.wordAt("alpha beta", 5))
    }

    @Test fun twoCaretsInTheSameWordTransformItOnce() {
        val ed = editor("abc")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(1))
        EditOps.changeCase(ed, true)
        assertEquals("ABC", ed.text.toString())
    }

    @Test fun theSingleCaretCaseBehaviourIsUnchanged() {
        val ed = editor("hello world")
        ed.setSelection(0, 2)
        EditOps.toggleCase(ed)
        assertEquals("HELLO world", ed.text.toString())
        assertEquals("HELLO", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertTrue(ed.extras.isEmpty())
    }
}
