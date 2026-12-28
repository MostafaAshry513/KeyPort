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
 * INSERT LINE ABOVE / BELOW AT EVERY CARET - one new line per caret's own line, carrying that line's indentation, every
 * caret on the new line, one undo; two carets on one line open one line; the single-caret path is unchanged.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class InsertLineAllTest {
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

    private fun caret(ed: KpEditor, at: Int) {
        val p = ed.text.indexer.getCharPosition(at)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
    }

    private fun caretSet(ed: KpEditor): List<Int> = (listOf(ed.cursor.left) + ed.extras.map { it.head }).sorted()

    // ---- the plan ------------------------------------------------------------------------------------------------

    @Test fun oneLineIsOpenedUnderEachCaretWithItsOwnIndentation() {
        val text = "a\n    b"
        val p = InsertLineAll.plan(text, listOf(Sel(0, 0), Sel(6, 6)), true)
        assertEquals(listOf(Rep(1, 1, "\n"), Rep(7, 7, "\n    ")), p.reps)
        assertEquals("each caret is on its own new line", listOf(2, 13), p.carets.map { it.head })
    }

    @Test fun aboveInsertsBeforeTheLineAndKeepsTheIndentation() {
        val p = InsertLineAll.plan("    a", listOf(Sel(5, 5)), false)
        assertEquals(listOf(Rep(0, 0, "    \n")), p.reps)
        assertEquals(4, p.carets[0].head)
    }

    @Test fun twoCaretsOnOneLineOpenOneLine() {
        val p = InsertLineAll.plan("abc", listOf(Sel(0, 0), Sel(2, 2)), true)
        assertEquals(1, p.reps.size)
        assertEquals("both carets land in the same place", listOf(4, 4), p.carets.map { it.head })
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun twoCaretsOpenALineUnderEachAndOneUndoRestoresThem() {
        val ed = editor("one\ntwo\n")
        caret(ed, 0)
        assertTrue(ed.toggleCaret(4))
        assertTrue(ed.insertLineAll(true))
        assertEquals("one\n\ntwo\n\n", ed.text.toString())
        assertEquals(listOf(4, 9), caretSet(ed))
        ed.undo()
        assertEquals("one\ntwo\n", ed.text.toString())
    }

    @Test fun twoCaretsOpenALineAboveEach() {
        val ed = editor("one\ntwo\n")
        caret(ed, 0)
        assertTrue(ed.toggleCaret(4))
        assertTrue(ed.insertLineAll(false))
        assertEquals("\none\n\ntwo\n", ed.text.toString())
        assertEquals(listOf(0, 5), caretSet(ed))
    }

    @Test fun theSingleCaretPathIsUnchanged() {
        val ed = editor("    x\n")
        caret(ed, 5)
        EditOps.insertLine(ed, true)
        assertEquals("    x\n    \n", ed.text.toString())
        assertTrue("no extras were invented", ed.extras.isEmpty())
    }
}
