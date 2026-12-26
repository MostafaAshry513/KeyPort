package io.github.rosemoe.sora.widget.component

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import app.keyport.ide.KpEditor
import app.keyport.ide.KpRobolectricRunner
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * A completion window that is NOT showing must not be placed when a character is inserted.
 *
 * Run ci4-6bb9's ACCEPT-PY-MEMBER-DOT read its dot window and found two `popup-pos ... items=17` lines after the app
 * had already dismissed the list (the line was written while the popup was hidden, carrying the previous list's
 * adapter count), so the row could not read "puts no list up" from the log. The caller is onContentChange's
 * ACTION_INSERT branch, which re-placed the window on every inserted character whether or not it was on screen.
 * When a request does return items the publish callback places the window itself before showing it, so nothing is
 * lost by leaving a hidden window alone.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CompletionHiddenPlacementTest {

    /** Counts the placement calls the completion window is asked to make. */
    private class Counting(editor: KpEditor) : EditorAutoCompletion(editor) {
        var placements = 0
        override fun updateCompletionWindowPosition(scrollEditor: Boolean) {
            placements++
            super.updateCompletionWindowPosition(scrollEditor)
        }
    }

    @Test
    fun aHiddenCompletionWindowIsNotPlacedOnAnInsertedCharacter() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText("A.mro()\n")
        act.setContentView(ed, ViewGroup.LayoutParams(800, 1200))
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 800, 1200)
        val counting = Counting(ed)
        ed.replaceComponent(EditorAutoCompletion::class.java, counting)
        counting.isEnabled = true
        counting.placements = 0
        ed.text.insert(0, 0, "p")
        assertEquals(
            "a hidden completion window must not be placed on an inserted character (ci4-6bb9: popup-pos items=17 while hidden)",
            0,
            counting.placements,
        )
    }
}
