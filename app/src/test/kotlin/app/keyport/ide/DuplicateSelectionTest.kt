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

/** Edit: Duplicate Selection copies exactly the selected text after itself, selects the copy, and is one undo step. */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DuplicateSelectionTest {
    /** The editor's production animator reads layout before an edit; Robolectric does not draw, and edits do not use it. */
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

    @Test fun selectionIsCopiedAfterItselfAndTheCopyIsSelected() {
        val ed = editor("alpha beta")
        ed.setSelectionRegion(0, 0, 0, 5)
        assertTrue(EditOps.duplicateSelection(ed))
        assertEquals("alphaalpha beta", ed.text.toString())
        assertEquals("the inserted copy is selected", "alpha", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun aMultilineSelectionIsCopiedByteForByte() {
        val ed = editor("one\ntwo tail")
        ed.setSelectionRegion(0, 0, 1, 3)
        assertTrue(EditOps.duplicateSelection(ed))
        assertEquals("one\ntwoone\ntwo tail", ed.text.toString())
    }

    @Test fun oneUndoRemovesTheCopy() {
        val ed = editor("alpha beta")
        ed.setSelectionRegion(0, 0, 0, 5)
        assertTrue(EditOps.duplicateSelection(ed))
        ed.undo()
        assertEquals("one undo step returns the original text", "alpha beta", ed.text.toString())
    }

    @Test fun paletteEntryUsesMainsContractAndCallsTheSelectionOperation() {
        // RENAMED, NOT MODIFIED IN PLACE (report 2026-12-27-524622f7 FAIL 110, decision from main 27 Dec): after the merge with
        // main the command is main's - Shift+Alt+D, word at caret when nothing is selected - so the test that described the
        // empty-chord + refusal wiring describes the wiring that actually exists now.
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            "the palette exposes Edit: Duplicate Selection with main's id and wires it to EditOps.duplicateSelection",
            Regex("Cmd\\(\"Edit: Duplicate Selection\", id = \"edit\\.duplicateSelection\"\\) \\{ editOp \\{ EditOps\\.duplicateSelection\\(it\\) \\} \\}").containsMatchIn(src),
        )
        assertTrue(
            "Shift+Alt+D reaches the same operation (main's dispatch branch)",
            Regex("KEYCODE_D -> \\{ keyRan\\(if \\(shift\\) \"edit\\.duplicateSelection\" else \"git\\.diff\"\\)").containsMatchIn(src),
        )
    }

    @Test fun noSelectionTakesTheWordAtTheCaret() {
        // MAIN'S FALLBACK, which this branch did not have: with nothing selected the word under the caret is duplicated, so the
        // chord is never a silent no-op (the refusal test that asserted the old behaviour was deleted, not modified).
        val ed = editor("alpha beta")
        ed.setSelection(0, 2)
        assertTrue(EditOps.duplicateSelection(ed))
        assertEquals("alphaalpha beta", ed.text.toString())
    }
}
