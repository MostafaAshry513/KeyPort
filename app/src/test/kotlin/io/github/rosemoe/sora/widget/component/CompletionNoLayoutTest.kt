package io.github.rosemoe.sora.widget.component

import android.app.Activity
import app.keyport.ide.KpEditor
import app.keyport.ide.KpRobolectricRunner
import io.github.rosemoe.sora.widget.CodeEditor
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * A completion placement asked for while the editor has no layout must not throw.
 *
 * `CodeEditor.setLayoutFactory` (CodeEditor.java:1714) sets `layout = null` and then rebuilds it, and
 * `EditorAutoCompletion.updateCompletionWindowPosition` dereferences `editor.getLayout()` at its first line
 * (EditorAutoCompletion.java:307) while `KpCompletionWindow`'s geometry asks the same layout for the caret row
 * (KpCompletionWindow.kt:34). A content change or a publish callback that lands inside that window - or any caller on an
 * editor whose layout was never built - throws NullPointerException from a placement that is only a diagnostic.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CompletionNoLayoutTest {

    @Test
    fun placementWithNoLayoutDoesNotThrow() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText("A.mro()\n")
        val f = CodeEditor::class.java.getDeclaredField("layout")
        f.isAccessible = true
        f.set(ed, null)
        ed.getComponent(EditorAutoCompletion::class.java).updateCompletionWindowPosition(true)
    }
}
