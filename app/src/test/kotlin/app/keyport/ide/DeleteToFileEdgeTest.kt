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
 * EDIT: DELETE TO END / START OF FILE - the document-sized siblings of delete-to-line-edge, at every caret.
 *
 * A selection deletes itself; overlapping tails/heads merge through MultiOps.normalize, so several carets produce one
 * rep for the shared region; one press is one undo step.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DeleteToFileEdgeTest {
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

    @Test fun pureRepsMergeOverlappingTailsAndHeadsAndSelectionsDeleteThemselves() {
        assertEquals(listOf(Rep(2, 6, "")), MultiOps.deleteToFileEnd("abcdef", listOf(Sel(2, 2), Sel(4, 4))))
        assertEquals(listOf(Rep(0, 4, "")), MultiOps.deleteToFileStart("abcdef", listOf(Sel(2, 2), Sel(4, 4))))
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.deleteToFileEnd("abcdef", listOf(Sel(1, 3))))
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.deleteToFileStart("abcdef", listOf(Sel(3, 1))))
    }

    @Test fun deleteToEndKeepsThePrefixBeforeTheCaretAndUndoRestores() {
        val ed = editor("alpha beta\ngamma\ndelta")
        ed.setSelection(1, 2)
        ed.deleteToFileEnd()
        assertEquals("alpha beta\nga", ed.text.toString())
        ed.undo()
        assertEquals("alpha beta\ngamma\ndelta", ed.text.toString())
    }

    @Test fun deleteToStartKeepsTheSuffixAfterTheCaretAndUndoRestores() {
        val ed = editor("alpha beta\ngamma\ndelta")
        ed.setSelection(1, 2)
        ed.deleteToFileStart()
        assertEquals("mma\ndelta", ed.text.toString())
        ed.undo()
        assertEquals("alpha beta\ngamma\ndelta", ed.text.toString())
    }

    @Test fun everyCaretTakesItsOwnSideAndOverlapsMerge() {
        val end = editor("alpha beta\ngamma\ndelta")
        end.setSelection(1, 2)
        assertTrue(end.toggleCaret(2))
        end.deleteToFileEnd()
        assertEquals("al", end.text.toString())

        val start = editor("alpha beta\ngamma\ndelta")
        start.setSelection(1, 2)
        assertTrue(start.toggleCaret(2))
        start.deleteToFileStart()
        assertEquals("mma\ndelta", start.text.toString())
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Delete to End of File\", \"\") { editOp { (it as? KpEditor)?.deleteToFileEnd() } }"))
        assertTrue(act.contains("Cmd(\"Edit: Delete to Start of File\", \"\") { editOp { (it as? KpEditor)?.deleteToFileStart() } }"))
        assertTrue(act.contains("\"edit.deleteToFileEnd\" to { editOp { (it as? KpEditor)?.deleteToFileEnd() } }"))
        assertTrue(act.contains("\"edit.deleteToFileStart\" to { editOp { (it as? KpEditor)?.deleteToFileStart() } }"))
    }
}
