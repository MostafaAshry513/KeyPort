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

/**
 * EDIT: SELECT WORD AT CARET - the word under the caret selected in one command instead of a long-press drag.
 *
 * Boundaries are MultiOps.wordAt's (the same left-side-wins rule Copy Word and Select All Occurrences use). Over
 * whitespace/punctuation nothing is selected and the command reports why; the palette row and bindable id are pinned
 * from the source.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SelectWordAtCaretTest {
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

    @Test fun theWordUnderTheCaretIsSelected() {
        val ed = editor("alpha beta")
        ed.setSelection(0, 2)
        assertTrue(EditOps.selectWordAt(ed))
        assertEquals("alpha", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun theLeftSideWinsAtTheWordBoundaryAndTheSecondWordWorksToo() {
        val atBoundary = editor("alpha beta")
        atBoundary.setSelection(0, 5)
        assertTrue(EditOps.selectWordAt(atBoundary))
        assertEquals("alpha", atBoundary.text.substring(atBoundary.cursor.left, atBoundary.cursor.right))

        val second = editor("alpha beta")
        second.setSelection(0, 8)
        assertTrue(EditOps.selectWordAt(second))
        assertEquals("beta", second.text.substring(second.cursor.left, second.cursor.right))
    }

    @Test fun overWhitespaceNothingIsSelectedAndTheCommandReturnsFalse() {
        val ed = editor("alpha  beta")
        ed.setSelection(0, 6)
        assertFalse(EditOps.selectWordAt(ed))
        assertFalse(ed.cursor.isSelected)
        assertEquals("alpha  beta", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select Word at Caret\", \"\") { editOp { if (!EditOps.selectWordAt(it)) say(\"edit.selectWord\", \"No word at the caret\") } }"))
        assertTrue(act.contains("\"edit.selectWord\" to { editOp { if (!EditOps.selectWordAt(it)) say(\"edit.selectWord\", \"No word at the caret\") } }"))
    }
}
