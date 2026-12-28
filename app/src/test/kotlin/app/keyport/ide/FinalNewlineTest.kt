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
 * EDIT: TOGGLE FINAL NEWLINE - add the missing newline after the last line, or remove the one that is there; only the
 * newline at the very end changes, in one undo step. Returns true when a newline was removed.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class FinalNewlineTest {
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

    @Test fun aMissingFinalNewlineIsAddedThenRemovedAndOneUndoRestores() {
        val ed = editor("a\nb")
        assertFalse("added, not removed", EditOps.toggleFinalNewline(ed))
        assertEquals("a\nb\n", ed.text.toString())
        assertTrue("removed, not added", EditOps.toggleFinalNewline(ed))
        assertEquals("a\nb", ed.text.toString())
        ed.undo()
        assertEquals("a\nb\n", ed.text.toString())
    }

    @Test fun onlyOneTrailingNewlineIsToggled() {
        val ed = editor("a\n\n")
        assertTrue(EditOps.toggleFinalNewline(ed))
        assertEquals("blank line before the final newline stays", "a\n", ed.text.toString())
    }

    @Test fun theEmptyDocumentAndASingleNewlineToggleCleanly() {
        val empty = editor("")
        assertFalse(EditOps.toggleFinalNewline(empty))
        assertEquals("\n", empty.text.toString())
        assertTrue(EditOps.toggleFinalNewline(empty))
        assertEquals("", empty.text.toString())

        val nl = editor("\n")
        assertTrue(EditOps.toggleFinalNewline(nl))
        assertEquals("", nl.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Toggle Final Newline\", \"\") { editOp { toast(if (EditOps.toggleFinalNewline(it)) \"Final newline removed\" else \"Final newline added\") } }"))
        assertTrue(act.contains("\"edit.toggleFinalNewline\" to { editOp { toast(if (EditOps.toggleFinalNewline(it)) \"Final newline removed\" else \"Final newline added\") } }"))
    }
}
