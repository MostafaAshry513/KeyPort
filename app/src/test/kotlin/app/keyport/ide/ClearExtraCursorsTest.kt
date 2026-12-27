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
 * EDIT: CLEAR EXTRA CURSORS FROM THE PALETTE - the palette can add a caret below/above, but a phone has no Esc key to
 * drop the extras again (`clearExtras` was reachable only as an id, with no palette row). The row uses the existing
 * bindable id `edit.clearCursors`; this drives the real KpEditor to confirm only the primary caret survives.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class ClearExtraCursorsTest {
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

    @Test fun clearExtrasLeavesOnlyThePrimaryCaretAndDoesNotEditTheText() {
        val ed = editor("alpha\nbeta")
        ed.setSelection(0, 1)
        assertTrue(ed.toggleCaret(8))
        assertTrue("an extra caret exists before the command", ed.extras.isNotEmpty())
        ed.clearExtras()
        assertTrue("every extra caret is gone", ed.extras.isEmpty())
        assertEquals("the primary caret stays where it was", 1, ed.cursor.left)
        assertEquals("alpha\nbeta", ed.text.toString())
    }

    @Test fun thePaletteRowUsesTheExistingBindableIdAndHandler() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Clear Extra Cursors\", \"\") { (editor as? KpEditor)?.clearExtras() }"))
        assertTrue(act.contains("\"edit.clearCursors\" to { (editor as? KpEditor)?.clearExtras() }"))
    }
}
