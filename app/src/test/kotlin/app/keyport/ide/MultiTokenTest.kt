package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * TOKEN TRANSFORMS AT EVERY CARET - Base64/URL/JSON transforms used only the primary cursor when extra carets existed.
 * With extras, each caret transforms its selection or word, overlapping words become one rep, one invalid target
 * aborts the whole command with no edit, and one press is one undo step. Single-caret behavior is unchanged (tested
 * by Base64EditTest/UrlCodecTest/JsonTextTest).
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MultiTokenTest {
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

    @Test fun base64EncodeTransformsEveryCaretWordAndUndoRestoresBoth() {
        val ed = editor("one two")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(4))
        assertTrue(EditOps.base64Encode(ed))
        assertEquals("b25l dHdv", ed.text.toString())
        ed.undo()
        assertEquals("one two", ed.text.toString())
    }

    @Test fun base64DecodeTransformsEveryCaretWordAndMergesTwoInOneWord() {
        val ed = editor("aGVsbG8 d29ybGQ")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(8))
        assertTrue(EditOps.base64Decode(ed))
        assertEquals("hello world", ed.text.toString())

        val same = editor("aGVsbG8")
        same.setSelection(0, 0)
        assertTrue(same.toggleCaret(3))
        assertTrue(EditOps.base64Decode(same))
        assertEquals("hello", same.text.toString())
    }

    @Test fun oneInvalidTargetAbortsTheWholeCommandWithNoEdit() {
        val ed = editor("aGVsbG8 ABCD")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(8))
        assertFalse(EditOps.base64Decode(ed))
        assertEquals("aGVsbG8 ABCD", ed.text.toString())
    }

    @Test fun theSharedTokenPathDelegatesOnlyWhenExtrasExist() {
        val ops = java.io.File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(ops.contains("if (ed is KpEditor && ed.extras.isNotEmpty()) return ed.transformTokenAll(f)"))
        val editor = java.io.File("src/main/kotlin/app/keyport/ide/KpEditor.kt").readText()
        assertTrue(editor.contains("fun transformTokenAll(f: (String) -> String?): Boolean"))
        assertTrue(editor.contains("applyReps { _, _ -> reps }"))
    }
}
