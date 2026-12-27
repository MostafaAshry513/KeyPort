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
 * EDIT: TOGGLE CASE - swap upper/lower on the selection, or the word at the caret when nothing is selected, in one
 * undo step. Uncased characters, digits, punctuation and whitespace stay as they are, and one Char maps to one Char
 * so the selection covers the same span afterwards.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class ToggleCaseTest {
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

    @Test fun lettersSwapCaseAndEverythingElseStays() {
        assertEquals("hELLO wORLD", EditOps.toggleCaseText("Hello World"))
        assertEquals("ABCxyz123!Éé", EditOps.toggleCaseText("abcXYZ123!éÉ"))
        assertEquals("a\n\tb 1", EditOps.toggleCaseText("A\n\tB 1"))
    }

    @Test fun applyingItTwiceReturnsTheOriginalText() {
        val text = "Hello, World 123!"
        assertEquals(text, EditOps.toggleCaseText(EditOps.toggleCaseText(text)))
    }

    @Test fun aSelectionTogglesAloneAndStaysSelected() {
        val ed = editor("Hello World")
        ed.setSelectionRegion(0, 0, 0, 5)
        EditOps.toggleCase(ed)
        assertEquals("hELLO World", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals("hELLO", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun noSelectionTogglesTheWordAtTheCaret() {
        val ed = editor("Hello there")
        ed.setSelection(0, 2)
        EditOps.toggleCase(ed)
        assertEquals("hELLO there", ed.text.toString())
        assertEquals("hELLO", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun oneUndoRestoresTheOriginalCase() {
        val ed = editor("Hello World")
        ed.setSelectionRegion(0, 0, 0, 5)
        EditOps.toggleCase(ed)
        assertEquals("hELLO World", ed.text.toString())
        ed.undo()
        assertEquals("Hello World", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Toggle Case\", \"\") { editOp { EditOps.toggleCase(it) } }"))
        assertTrue(act.contains("\"edit.toggleCase\" to { editOp { EditOps.toggleCase(it) } }"))
    }
}
