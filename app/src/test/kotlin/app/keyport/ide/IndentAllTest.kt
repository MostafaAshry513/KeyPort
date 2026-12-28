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
 * INDENT / OUTDENT AT EVERY CARET - every line any caret touches is indented once, the whole batch is one undo, each
 * caret follows its own text, and a single caret keeps exactly the behaviour it had.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class IndentAllTest {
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

    @Test fun everyLineUnderACaretIsIndentedOnce() {
        val text = "a\nb\nc"
        val p = IndentAll.plan(text, listOf(Sel(0, 0), Sel(2, 2)), "  ", false) { 0 }
        assertEquals(listOf(Rep(0, 0, "  "), Rep(2, 2, "  ")), p.reps)
        assertEquals("each caret follows its own line", listOf(2, 6), p.carets.map { it.head })
    }

    @Test fun twoCaretsOnOneLineIndentItOnce() {
        val p = IndentAll.plan("abc", listOf(Sel(0, 0), Sel(2, 2)), "  ", false) { 0 }
        assertEquals(listOf(Rep(0, 0, "  ")), p.reps)
    }

    @Test fun aBlankLineIsNotIndentedAndOutdentRemovesOneLevel() {
        assertTrue("a blank line has nothing to indent", IndentAll.plan("a\n\nb", listOf(Sel(2, 2)), "  ", false) { 0 }.reps.isEmpty())
        val p = IndentAll.plan("    x", listOf(Sel(6, 6)), "  ", true) { IndentStyle.outdentChars(it) }
        assertEquals(listOf(Rep(0, 4, "")), p.reps)
        assertEquals("the caret lands on the text", 2, p.carets[0].head)
    }

    @Test fun aCaretInsideTheRemovedWhitespaceLandsAtTheLineStart() {
        val p = IndentAll.plan("    x", listOf(Sel(2, 2)), "  ", true) { IndentStyle.outdentChars(it) }
        assertEquals(0, p.carets[0].head)
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun twoCaretsIndentTheirOwnLinesAndOneUndoRestoresThem() {
        val ed = editor("one\ntwo\n")
        caret(ed, 0)
        assertTrue(ed.toggleCaret(4))
        assertTrue(ed.indentAll(false))
        val u = IndentStyle.unit
        assertEquals(u + "one\n" + u + "two\n", ed.text.toString())
        assertEquals("both carets moved with their lines", listOf(u.length, u.length * 2 + 4), caretSet(ed))
        ed.undo()
        assertEquals("one\ntwo\n", ed.text.toString())
    }

    @Test fun twoCaretsOutdentTheirOwnLines() {
        val ed = editor("    one\n    two\n")
        caret(ed, 4)
        assertTrue(ed.toggleCaret(12))
        assertTrue(ed.indentAll(true))
        assertEquals("one\ntwo\n", ed.text.toString())
        assertEquals(listOf(0, 4), caretSet(ed))
    }

    @Test fun theSingleCaretPathIsUnchanged() {
        val ed = editor("x\n")
        caret(ed, 0)
        EditOps.indent(ed, false)
        assertEquals(IndentStyle.unit + "x\n", ed.text.toString())
        assertTrue("no extras were invented", ed.extras.isEmpty())
    }

    @Test fun nothingToOutdentIsRefused() {
        val ed = editor("x\ny\n")
        caret(ed, 0)
        assertTrue(ed.toggleCaret(2))
        assertFalse(ed.indentAll(true))
        assertEquals("x\ny\n", ed.text.toString())
    }
}
