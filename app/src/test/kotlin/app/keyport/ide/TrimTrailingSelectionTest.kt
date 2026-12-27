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
 * EDIT: TRIM TRAILING WHITESPACE IN SELECTION - the selection-scoped sibling of the whole-document trim.
 *
 * Only the touched lines lose trailing spaces/tabs; the caret's line when nothing is selected; a selection ending at
 * column 0 of a later line does not take that line; one batch edit and one undo; the rest of the file stays byte-for-byte.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class TrimTrailingSelectionTest {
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

    @Test fun onlyTheSelectedLinesLoseTrailingWhitespace() {
        val ed = editor("a  \n b \t\nc  ")
        ed.setSelectionRegion(0, 0, 1, 1)
        assertEquals(2, EditOps.trimTrailingSelection(ed))
        assertEquals("a\n b\nc  ", ed.text.toString())
    }

    @Test fun noSelectionTrimsTheCaretLineAlone() {
        val ed = editor("a  \nb  ")
        ed.setSelection(1, 0)
        assertEquals(1, EditOps.trimTrailingSelection(ed))
        assertEquals("a  \nb", ed.text.toString())
    }

    @Test fun aSelectionEndingAtColumnZeroDoesNotTakeTheNextLine() {
        val ed = editor("a  \nb  ")
        ed.setSelectionRegion(0, 0, 1, 0)
        assertEquals(1, EditOps.trimTrailingSelection(ed))
        assertEquals("a\nb  ", ed.text.toString())
    }

    @Test fun noTrailingWhitespaceChangesNothing() {
        val ed = editor("a\nb\n")
        ed.setSelection(0, 0)
        assertEquals(0, EditOps.trimTrailingSelection(ed))
        assertEquals("a\nb\n", ed.text.toString())
    }

    @Test fun oneUndoRestoresEveryTrimmedLine() {
        val ed = editor("a  \n b \t\nc  ")
        ed.setSelectionRegion(0, 0, 2, 1)
        assertEquals(3, EditOps.trimTrailingSelection(ed))
        assertEquals("a\n b\nc", ed.text.toString())
        ed.undo()
        assertEquals("a  \n b \t\nc  ", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Trim Trailing Whitespace in Selection\", \"\") { editOp { val n = EditOps.trimTrailingSelection(it);"))
        assertTrue(act.contains("\"edit.trimTrailingSelection\" to { editOp { val n = EditOps.trimTrailingSelection(it);"))
    }
}
