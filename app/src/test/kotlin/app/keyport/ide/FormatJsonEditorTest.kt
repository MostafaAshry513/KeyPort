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
 * EDIT: FORMAT JSON IN A REAL EDITOR - the selection when there is one (formatted and kept selected), otherwise the
 * whole document (caret at 0:0); one undo restores the original; invalid JSON leaves the buffer and selection alone.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class FormatJsonEditorTest {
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

    @Test fun wholeDocumentFormatsAndTheCaretGoesToTheStart() {
        val ed = editor("{\"a\":1,\"b\":[1,2]}")
        ed.setSelection(0, 5)
        ed.setSelection(0, 0)
        assertTrue(EditOps.formatJson(ed))
        assertEquals("{\n  \"a\": 1,\n  \"b\": [\n    1,\n    2\n  ]\n}", ed.text.toString())
        assertEquals(0, ed.cursor.left)
    }

    @Test fun aSelectionIsFormattedAloneAndStaysSelected() {
        val ed = editor("prefix {\"a\":1} suffix")
        ed.setSelectionRegion(0, 7, 0, 14)
        assertTrue(EditOps.formatJson(ed))
        assertEquals("prefix {\n  \"a\": 1\n} suffix", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals("{\n  \"a\": 1\n}", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun invalidJsonLeavesTheBufferAndSelectionAlone() {
        val ed = editor("{\"a\":1,}")
        ed.setSelectionRegion(0, 0, 0, 3)
        assertFalse(EditOps.formatJson(ed))
        assertEquals("{\"a\":1,}", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals("the selection is untouched", 0, ed.cursor.left)
        assertEquals(3, ed.cursor.right)
    }

    @Test fun oneUndoRestoresTheOriginalFormatting() {
        val ed = editor("{\"a\":1}")
        ed.setSelection(0, 0)
        assertTrue(EditOps.formatJson(ed))
        assertEquals("{\n  \"a\": 1\n}", ed.text.toString())
        ed.undo()
        assertEquals("{\"a\":1}", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Format JSON\", \"\") { editOp { if (EditOps.formatJson(it)) toast(\"Formatted JSON\") else say(\"edit.formatJson\", \"Invalid JSON\") } }"))
        assertTrue(act.contains("\"edit.formatJson\" to { editOp { if (EditOps.formatJson(it)) toast(\"Formatted JSON\") else say(\"edit.formatJson\", \"Invalid JSON\") } }"))
    }

    @Test fun wholeDocumentMinifiesAndOneUndoRestoresIt() {
        val ed = editor("{\n  \"a\": [1, 2]\n}")
        ed.setSelection(0, 0)
        assertTrue(EditOps.minifyJson(ed))
        assertEquals("{\"a\":[1,2]}", ed.text.toString())
        ed.undo()
        assertEquals("{\n  \"a\": [1, 2]\n}", ed.text.toString())
    }

    @Test fun minifySelectionAloneKeepsTheRestAndSelectsTheResult() {
        val src = "pre {\"a\": 1} post"
        val ed = editor(src)
        ed.setSelectionRegion(0, 4, 0, 12)
        assertTrue(EditOps.minifyJson(ed))
        assertEquals("pre {\"a\":1} post", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals("{\"a\":1}", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun invalidJsonLeavesTheBufferAloneForMinifyTooAndThePaletteRowExists() {
        val ed = editor("{\"a\": 1,}")
        ed.setSelection(0, 0)
        assertFalse(EditOps.minifyJson(ed))
        assertEquals("{\"a\": 1,}", ed.text.toString())
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Minify JSON\", \"\") { editOp { if (EditOps.minifyJson(it)) toast(\"Minified JSON\") else say(\"edit.minifyJson\", \"Invalid JSON\") } }"))
        assertTrue(act.contains("\"edit.minifyJson\" to { editOp { if (EditOps.minifyJson(it)) toast(\"Minified JSON\") else say(\"edit.minifyJson\", \"Invalid JSON\") } }"))
    }

}
