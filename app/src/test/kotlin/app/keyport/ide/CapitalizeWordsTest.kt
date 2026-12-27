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
 * EDIT: CAPITALIZE EACH WORD - the first cased letter of each whitespace-separated word upper case and the rest lower
 * case, in the selection or the word at the caret when nothing is selected. One undo step.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CapitalizeWordsTest {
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

    @Test fun eachWhitespaceWordGetsAnUpperFirstLetterAndLowerRest() {
        assertEquals("Hello World", EditOps.capitalizeWordsText("HELLO wORLD"))
        assertEquals("Don't Stop", EditOps.capitalizeWordsText("don't STOP"))
        assertEquals("Foo-bar A1b", EditOps.capitalizeWordsText("foo-bar a1b"))
        assertEquals("One\nTwo\tThree", EditOps.capitalizeWordsText("ONE\nTWO\tTHREE"))
    }

    @Test fun alreadyCapitalizedTextIsUnchanged() {
        assertEquals("Hello World", EditOps.capitalizeWordsText("Hello World"))
        assertEquals("", EditOps.capitalizeWordsText(""))
        assertEquals("   ", EditOps.capitalizeWordsText("   "))
    }

    @Test fun aSelectionIsCapitalizedAloneAndStaysSelected() {
        val ed = editor("hello world")
        ed.setSelectionRegion(0, 0, 0, 5)
        EditOps.capitalizeWords(ed)
        assertEquals("Hello world", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals("Hello", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun noSelectionCapitalizesTheWordAtTheCaret() {
        val ed = editor("hello world")
        ed.setSelection(0, 2)
        EditOps.capitalizeWords(ed)
        assertEquals("Hello world", ed.text.toString())
        assertEquals("Hello", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun oneUndoRestoresTheOriginalText() {
        val ed = editor("hello world")
        ed.setSelectionRegion(0, 0, 0, 11)
        EditOps.capitalizeWords(ed)
        assertEquals("Hello World", ed.text.toString())
        ed.undo()
        assertEquals("hello world", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Capitalize Each Word\", \"\") { editOp { EditOps.capitalizeWords(it) } }"))
        assertTrue(act.contains("\"edit.capitalizeWords\" to { editOp { EditOps.capitalizeWords(it) } }"))
    }
}
