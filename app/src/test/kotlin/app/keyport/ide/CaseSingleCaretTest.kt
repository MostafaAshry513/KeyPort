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
 * MAIN'S SINGLE-CARET CASE PATH IS STILL REACHABLE AFTER THE MERGE.
 *
 * The merge put this branch's batch path (`transformCaseAll`) in front of `changeCase`, guarded by `extras.isNotEmpty()`. That guard
 * is the whole question: if it also caught the one-caret case, main's refactor (`recase` / `recaseEndColumn`) would be dead code that
 * still compiles and still passes its own tests. This drives the one-caret case through the editor and asserts main's behaviour -
 * the text is recased, a no-change selection writes nothing, and the caret lands at `recaseEndColumn`.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CaseSingleCaretTest {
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

    @Test fun oneCaretTakesMainsPathAndLandsWhereRecaseEndColumnSays() {
        val ed = editor("alpha beta")
        ed.setSelectionRegion(0, 0, 0, 5)
        assertEquals("no extra carets, so the batch path must not claim this", true, ed.extras.isEmpty())
        EditOps.changeCase(ed, true)
        assertEquals("ALPHA beta", ed.text.toString())
        // recaseEndColumn(l1, c1, l2, out) with l1 == l2 is c1 + out.length.
        // recaseEndColumn(l1, c1, l2, out) with l1 == l2 is c1 + out.length: the selection is the recased word.
        assertEquals(0, ed.cursor.left)
        assertEquals(5, ed.cursor.right)
    }

    @Test fun aSelectionThatWouldNotChangeWritesNothingAndKeepsItsSelection() {
        val ed = editor("ALPHA beta")
        ed.setSelectionRegion(0, 0, 0, 5)
        EditOps.changeCase(ed, true)          // already upper: recase answers null, so nothing is written
        assertEquals("ALPHA beta", ed.text.toString())
        assertEquals(0, ed.cursor.left)
        assertEquals(5, ed.cursor.right)
        ed.undo()                              // nothing to undo: the text is unchanged
        assertEquals("ALPHA beta", ed.text.toString())
    }
}
