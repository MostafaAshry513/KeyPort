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
 * THE APPLY HALF OF THE OTHER SORTS, IN A REAL EDITOR.
 *
 * `LengthSortEditorTest` covers the two length commands; the rest of `EditOps`' block operations had no editor-level test at
 * all - their pure halves are pinned (`EditOps.sortBlock`, `sortBlockNumeric`, `NaturalSort`, `LineDiff`'s neighbours) but
 * nothing checked that the command replaces the range it means to. A sort that orders correctly and replaces one line short
 * would pass every pure test and corrupt the block.
 *
 * Each case asserts the TEXT, because the text is what the reader keeps.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SortApplyEditorTest {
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

    @Test fun theTextSortGoesBothWays() {
        val a = editor("b\na\nc\n")
        a.setSelection(0, 0)
        EditOps.sortLines(a, false)
        assertEquals("a\nb\nc\n", a.text.toString())

        val d = editor("b\na\nc\n")
        d.setSelection(0, 0)
        EditOps.sortLines(d, true)
        assertEquals("c\nb\na\n", d.text.toString())
    }

    @Test fun theNumericSortOrdersNumbersAsNumbers() {
        val ed = editor("10\n2\n1\n")
        ed.setSelection(0, 0)
        EditOps.sortLinesNumeric(ed, false)
        assertEquals("1\n2\n10\n", ed.text.toString())
    }

    @Test fun theNaturalSortHandlesNumbersInsideText() {
        val ed = editor("item10\nitem2\nitem1\n")
        ed.setSelection(0, 0)
        EditOps.sortLinesNatural(ed)
        assertEquals("item1\nitem2\nitem10\n", ed.text.toString())
    }

    @Test fun theReverseKeepsEveryLine() {
        val ed = editor("a\nb\nc\n")
        ed.setSelection(0, 0)
        EditOps.reverseLines(ed)
        assertEquals("c\nb\na\n", ed.text.toString())
    }

    @Test fun theDuplicateRemovalReportsWhatItRemoved() {
        val ed = editor("a\nb\na\n")
        ed.setSelection(0, 0)
        assertEquals(1, EditOps.removeDuplicateLines(ed))
        assertEquals("a\nb\n", ed.text.toString())
    }

    @Test fun theTrailingWhitespaceTrimTouchesOnlyTheEnds() {
        val ed = editor("a  \n  b\t\nc\n")
        ed.setSelection(0, 0)
        assertTrue(EditOps.trimTrailing(ed) >= 2)
        assertEquals("a\n  b\nc\n", ed.text.toString())
    }
}
