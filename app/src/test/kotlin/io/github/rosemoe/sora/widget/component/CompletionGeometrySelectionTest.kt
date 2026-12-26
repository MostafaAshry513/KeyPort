package io.github.rosemoe.sora.widget.component

import android.app.Activity
import app.keyport.ide.KpEditor
import app.keyport.ide.KpRobolectricRunner
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * The completion window's geometry asks the layout for the caret row's offset on every placement, including the one a
 * content change triggers. When the cursor carries a multi-line selection, EditorRenderer.applySelectedTextRange reads
 * the line length from `lineBuf`, a field only filled once the editor has drawn; before the first draw it is null and
 * the placement throws NullPointerException at KpCompletionWindow's getCharLayoutOffset call. The geometry is only
 * diagnostic text appended to the popup-pos line - it must never take the editor down.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CompletionGeometrySelectionTest {

    @Test
    fun placementWithAMultiLineSelectionBeforeAnyDrawDoesNotThrow() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText("a\nb\nc\n")
        ed.setSelectionRegion(0, 0, 2, 1)
        ed.getComponent(EditorAutoCompletion::class.java).updateCompletionWindowPosition(true)
    }

    @Test
    fun insertingWithAMultiLineSelectionBeforeAnyDrawDoesNotThrow() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText("a\nb\nc\n")
        ed.setSelectionRegion(0, 0, 2, 1)
        ed.text.insert(0, 0, "x")
    }
}
