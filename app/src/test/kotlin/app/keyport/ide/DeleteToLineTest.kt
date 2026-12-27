package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * DELETE TO THE END / START OF A LINE - the rest of a long line in one command on a phone, at every caret.
 *
 * The pure half pins the boundaries that make it safe: the line break is not deleted, an empty side is a no-op rather
 * than eating a neighbour, a selection deletes only itself, CRLF keeps its CR, and two carets on one line do not double
 * delete. The editor half runs the real KpEditor for the single-undo step and the palette wiring.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DeleteToLineTest {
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

    @Test fun endDeletionStopsBeforeTheLineBreak() {
        assertEquals(listOf(Rep(4, 9, "")), MultiOps.deleteToLineEnd("abcd efgh\nnext", listOf(Sel(4, 4))))
    }

    @Test fun endDeletionAtTheEndOfTheLineIsEmptyAndKeepsTheLineBreak() {
        assertEquals(listOf(Rep(9, 9, "")), MultiOps.deleteToLineEnd("abcd efgh\nnext", listOf(Sel(9, 9))))
    }

    @Test fun endDeletionOnTheLastLineWithNoNewlineTakesTheRest() {
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.deleteToLineEnd("abc", listOf(Sel(1, 1))))
    }

    @Test fun endDeletionKeepsACrLfLineBreakWhole() {
        // "abc\r\nx": deleting from 1 must stop before the \r, which belongs to the line break.
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.deleteToLineEnd("abc\r\nx", listOf(Sel(1, 1))))
    }

    @Test fun endDeletionWithASelectionDeletesTheSelectionOnly() {
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.deleteToLineEnd("abcdef", listOf(Sel(3, 1))))
    }

    @Test fun twoCaretsOnOneLineMergeTheirEndDeletions() {
        // Both ranges end at 6, so they must become one rep from the earlier caret, not two deletions of the same tail.
        assertEquals(listOf(Rep(1, 6, "")), MultiOps.deleteToLineEnd("abcdef", listOf(Sel(1, 1), Sel(3, 3))))
        assertEquals(listOf(Rep(0, 6, "")), MultiOps.deleteToLineEnd("abcdef", listOf(Sel(0, 0), Sel(3, 3))))
    }

    @Test fun startDeletionStopsAtTheLineStartAndKeepsTheLineBreak() {
        assertEquals(listOf(Rep(0, 5, "")), MultiOps.deleteToLineStart("  abc def", listOf(Sel(5, 5))))
        assertEquals(listOf(Rep(4, 6, "")), MultiOps.deleteToLineStart("one\ntwo", listOf(Sel(6, 6))))
    }

    @Test fun startDeletionAtColumnZeroIsEmpty() {
        assertEquals(listOf(Rep(4, 4, "")), MultiOps.deleteToLineStart("one\ntwo", listOf(Sel(4, 4))))
        assertEquals(listOf(Rep(0, 0, "")), MultiOps.deleteToLineStart("two", listOf(Sel(0, 0))))
    }

    @Test fun startDeletionWithASelectionDeletesTheSelectionOnly() {
        assertEquals(listOf(Rep(2, 5, "")), MultiOps.deleteToLineStart("one two", listOf(Sel(5, 2))))
    }

    @Test fun theEditorDeletesToLineEndsAtEveryCaretAndOneUndoRestoresIt() {
        val ed = editor("one two\nthree four\n")
        ed.setSelection(0, 3)
        assertTrue(ed.toggleCaret(13)) // line two, after "three"
        ed.deleteToLineEnd()
        assertEquals("one\nthree\n", ed.text.toString())
        ed.undo()
        assertEquals("one undo restores both lines", "one two\nthree four\n", ed.text.toString())
    }

    @Test fun theEditorDeletesFromLineStartAndOneUndoRestoresIt() {
        val ed = editor("alpha beta\ngamma delta\n")
        ed.setSelection(1, 6)
        ed.deleteToLineStart()
        assertEquals("alpha beta\ndelta\n", ed.text.toString())
        ed.undo()
        assertEquals("alpha beta\ngamma delta\n", ed.text.toString())
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            Regex("Cmd\\(\"Edit: Delete to End of Line\", \"\"\\) \\{ editOp \\{ \\(it as\\? KpEditor\\)\\?\\.deleteToLineEnd\\(\\) } }").containsMatchIn(act),
        )
        assertTrue(
            Regex("Cmd\\(\"Edit: Delete to Start of Line\", \"\"\\) \\{ editOp \\{ \\(it as\\? KpEditor\\)\\?\\.deleteToLineStart\\(\\) } }").containsMatchIn(act),
        )
        assertTrue(Regex("\"edit\\.deleteToLineEnd\" to \\{").containsMatchIn(act))
        assertTrue(Regex("\"edit\\.deleteToLineStart\" to \\{").containsMatchIn(act))
        val ed = File("src/main/kotlin/app/keyport/ide/KpEditor.kt").readText()
        assertTrue(Regex("fun deleteToLineEnd\\(\\) = applyReps").containsMatchIn(ed))
        assertTrue(Regex("fun deleteToLineStart\\(\\) = applyReps").containsMatchIn(ed))
    }
}
