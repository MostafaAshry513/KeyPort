package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE APPLY HALF OF THREE MORE BLOCK OPERATIONS, IN A REAL EDITOR.
 *
 * `SortApplyEditorTest` covered the sorts; these three had a pure half and no editor-level test, so nothing checked that the
 * command replaces the range it means to. Each case asserts the TEXT, because the text is what the reader keeps, and the
 * COUNT where the command returns one.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class BlockOpsEditorTest {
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
        ed.measure(View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 800, 600)
        return ed
    }

    @Test fun theBlankLinesGoAndTheCountSaysHowMany() {
        val ed = editor("a\n\nb\n\n\nc\n")
        ed.setSelection(0, 0)
        assertEquals(3, EditOps.removeBlankLines(ed))
        assertEquals("a\nb\nc\n", ed.text.toString())
    }

    @Test fun theAnsiCodesGoAndTheCountSaysHowMany() {
        val ed = editor("\u001B[31mred\u001B[0m plain\n")
        ed.setSelection(0, 0)
        assertEquals(2, EditOps.stripAnsi(ed))
        assertEquals("red plain\n", ed.text.toString())
    }

    @Test fun aBlockWithNoBlankLineIsLeftAlone() {
        val ed = editor("a\nb\n")
        ed.setSelection(0, 0)
        assertEquals(0, EditOps.removeBlankLines(ed))
        assertEquals("a\nb\n", ed.text.toString())
    }

    @Test fun theSelectionIsTheScope() {
        val ed = editor("a\n\nb\n\nc\n")
        // Only lines 0..2 are in scope, so the blank line at 1 goes and the one at 3 stays.
        ed.setSelectionRegion(0, 0, 2, 1)
        assertTrue(EditOps.removeBlankLines(ed) >= 1)
        assertEquals("a\nb\n\nc\n", ed.text.toString())
    }
}
