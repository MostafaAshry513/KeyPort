package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * SORTING BY LENGTH IN A REAL EDITOR: the apply half of the two commands.
 *
 * `LengthSortTest` pins the ORDER; this pins what the command does with it - the block is replaced in one edit, the whole
 * block is left selected, and a block already in order is left alone. Without this, the ordering could be right and the
 * command could still replace the wrong range.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class LengthSortEditorTest {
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

    @Test fun theShortestLineComesFirstAndTheBlockStaysSelected() {
        val ed = editor("ccc\na\nbb\n")
        ed.setSelection(0, 0)
        EditOps.sortLinesByLength(ed, false)
        assertEquals("a\nbb\nccc\n", ed.text.toString())
        assertEquals("the whole block is selected", 0, ed.cursor.leftLine)
        assertEquals("and it ends on the last sorted line", 2, ed.cursor.rightLine)
    }

    @Test fun theLongestLineComesFirst() {
        val ed = editor("a\nccc\nbb\n")
        ed.setSelection(0, 0)
        EditOps.sortLinesByLength(ed, true)
        assertEquals("ccc\nbb\na\n", ed.text.toString())
    }

    @Test fun aBlockAlreadyInOrderIsLeftAlone() {
        val ed = editor("a\nbb\nccc\n")
        ed.setSelection(0, 0)
        EditOps.sortLinesByLength(ed, false)
        assertEquals("a\nbb\nccc\n", ed.text.toString())
    }

    @Test fun aSelectionSortsOnlyWhatIsSelected() {
        val ed = editor("zzz\nccc\na\nbb\n")
        // Lines 1..3 ("ccc", "a", "bb"), leaving the first line alone.
        ed.setSelectionRegion(1, 0, 3, 2)
        EditOps.sortLinesByLength(ed, false)
        assertEquals("zzz\na\nbb\nccc\n", ed.text.toString())
    }
}
