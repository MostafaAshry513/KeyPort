package io.github.rosemoe.sora.widget.component

import android.app.Activity
import android.content.Context
import android.view.View
import android.view.ViewGroup
import app.keyport.ide.KpEditor
import app.keyport.ide.KpRobolectricRunner
import io.github.rosemoe.sora.widget.CodeEditor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * A completion placement asked for while the editor has no layout must not throw, and the reason it does not throw is
 * the layout guard rather than anything else returning first.
 *
 * `CodeEditor.setLayoutFactory` (CodeEditor.java:1714) sets `layout = null` and then rebuilds it, and
 * `EditorAutoCompletion.updateCompletionWindowPosition` dereferences `editor.getLayout()` on its first line while
 * `KpCompletionWindow`'s geometry asks the same layout for the caret row. A content change or a publish callback that
 * lands inside that window - or any caller on an editor whose layout was never built - threw NullPointerException from a
 * placement that is only a diagnostic.
 *
 * THE COUNT IS THE WITNESS. "Does not throw" alone cannot tell a guard from a method that returned for some other
 * reason, so the placement's first call after the guard - `editor.updateCursorAnchor()` - is counted here: zero with no
 * layout, more than zero with one. The two halves together say the guard is what stopped it.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CompletionNoLayoutTest {

    /** A KpEditor that counts the anchor call a placement makes once it is past the layout guard. */
    private class CountingEditor(ctx: Context) : KpEditor(ctx) {
        var anchors = 0
        override fun updateCursorAnchor(): Float {
            anchors++
            return super.updateCursorAnchor()
        }

        /** `createLayout` is protected; this subclass is the only place the test may ask for a layout to exist. */
        fun buildLayout() = createLayout()
    }

    private fun editor(text: String): CountingEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = CountingEditor(act)
        ed.setText(text)
        act.setContentView(ed, ViewGroup.LayoutParams(800, 1200))
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 800, 1200)
        ed.buildLayout()
        return ed
    }

    private fun withoutLayout(ed: KpEditor) {
        val f = CodeEditor::class.java.getDeclaredField("layout")
        f.isAccessible = true
        f.set(ed, null)
    }

    @Test
    fun aPlacementWithALayoutRunsAndAsksTheAnchor() {
        val ed = editor("A.mro()\n")
        assertNotNull("this half means nothing without a layout to place against", ed.layout)
        try {
            ed.getComponent(EditorAutoCompletion::class.java).updateCompletionWindowPosition(true)
        } catch (t: Throwable) {
            // The assertion below is about the guard, not about Robolectric placing a popup window: a window that cannot
            // be placed here says nothing about whether the placement got past the guard, and the anchor count does.
        }
        assertTrue("a placement with a layout must get past the guard and ask the anchor", ed.anchors > 0)
    }

    @Test
    fun aPlacementWithNoLayoutReturnsBeforeItAsksTheAnchor() {
        val ed = editor("A.mro()\n")
        withoutLayout(ed)
        ed.getComponent(EditorAutoCompletion::class.java).updateCompletionWindowPosition(true)
        assertEquals("a placement with no layout must return at the guard, not merely fail to throw", 0, ed.anchors)
    }
}
