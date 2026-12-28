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
 * TOGGLE LINE COMMENT AT EVERY CARET - every line any caret touches is commented once at the shallowest indentation,
 * or uncommented when the whole batch is already commented; one undo, each caret follows its text, and the
 * single-caret path is unchanged.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CommentAllTest {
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

    @Test fun everyLineUnderACaretIsCommentedOnceAtTheShallowestIndentation() {
        val text = "a\n    b"
        val p = CommentAll.plan(text, listOf(Sel(0, 0), Sel(6, 6)), "# ")
        assertEquals("the prefix goes at the shallowest indentation of the batch", listOf(Rep(0, 0, "# "), Rep(2, 2, "# ")), p.reps)
        assertEquals("both insertions sit before the second caret", listOf(2, 10), p.carets.map { it.head })
        assertTrue(p.commented)
    }

    @Test fun aFullyCommentedBatchIsUncommented() {
        val p = CommentAll.plan("# a\n# b", listOf(Sel(0, 0), Sel(4, 4)), "# ")
        assertEquals("the marker and its space both go", listOf(Rep(0, 2, ""), Rep(4, 6, "")), p.reps)
        assertFalse(p.commented)
    }

    @Test fun oneUncommentedLineCommentsTheWholeBatch() {
        val p = CommentAll.plan("# a\nb", listOf(Sel(0, 0), Sel(4, 4)), "# ")
        assertTrue("a half-commented batch goes one way only", p.commented)
        assertEquals(listOf(Rep(0, 0, "# "), Rep(4, 4, "# ")), p.reps)
    }

    @Test fun aBlankLineIsSkippedAndNothingToCommentIsRefused() {
        assertTrue(CommentAll.plan("a\n\nb", listOf(Sel(0, 0), Sel(4, 4)), "# ").reps.size == 2)
        assertTrue(CommentAll.plan("\n\n", listOf(Sel(0, 0)), "# ").reps.isEmpty())
    }

    @Test fun twoCaretsOnOneLineCommentItOnce() {
        assertEquals(1, CommentAll.plan("abc", listOf(Sel(0, 0), Sel(2, 2)), "# ").reps.size)
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun twoCaretsCommentTheirOwnLinesAndOneUndoRestoresThem() {
        val ed = editor("one\ntwo\n")
        caret(ed, 0)
        assertTrue(ed.toggleCaret(4))
        assertTrue(ed.commentAll("# "))
        assertEquals("# one\n# two\n", ed.text.toString())
        assertEquals("both carets moved with their lines", listOf(2, 8), caretSet(ed))
        ed.undo()
        assertEquals("one\ntwo\n", ed.text.toString())
    }

    @Test fun twoCaretsUncommentTheirOwnLines() {
        val ed = editor("# one\n# two\n")
        caret(ed, 2)
        assertTrue(ed.toggleCaret(8))
        assertTrue(ed.commentAll("# "))
        assertEquals("one\ntwo\n", ed.text.toString())
        assertEquals(listOf(0, 4), caretSet(ed))
    }

    @Test fun theSingleCaretPathIsUnchanged() {
        val ed = editor("x\n")
        caret(ed, 0)
        assertTrue(EditOps.toggleComment(ed, "source.python"))
        assertEquals("# x\n", ed.text.toString())
        assertTrue("no extras were invented", ed.extras.isEmpty())
    }

    @Test fun aBlockOnlyLanguageKeepsThePrimaryPath() {
        val ed = editor("<p>x</p>\n")
        caret(ed, 0)
        assertTrue(EditOps.toggleComment(ed, "text.html.basic"))
        assertEquals("<!--<p>x</p>-->\n", ed.text.toString())
    }
}
