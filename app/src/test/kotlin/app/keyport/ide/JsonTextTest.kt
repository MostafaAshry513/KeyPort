package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * EDIT: JSON ESCAPE / UNESCAPE STRING - the content of a JSON string (no outer quotes) in the selection or word at
 * the caret. Escape reuses MiniJson's escaping; unescape parses through MiniJson so all standard escapes and \uXXXX
 * surrogate pairs decode and invalid/truncated/raw-quote input is refused with null, leaving the buffer alone.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class JsonTextTest {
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

    @Test fun escapeAndUnescapeRoundTripQuotesBackslashesControlsAndUnicode() {
        val text = "he said \"hi\"\n\ttab\\path é😀\u0001"
        val esc = JsonText.escape(text)
        assertTrue(esc.contains("\\\""))
        assertTrue(esc.contains("\\n"))
        assertTrue(esc.contains("\\t"))
        assertTrue(esc.contains("\\\\"))
        assertEquals(text, JsonText.unescape(esc))
    }

    @Test fun standardEscapesAndUnicodeSurrogatePairsDecode() {
        assertEquals("a\nb", JsonText.unescape("a\\nb"))
        assertEquals("م", JsonText.unescape("\\u0645"))
        assertEquals("😀", JsonText.unescape("\\uD83D\\uDE00"))
        assertEquals("plain", JsonText.unescape("plain"))
    }

    @Test fun invalidTruncatedAndRawQuoteInputIsRefused() {
        assertNull(JsonText.unescape("\\x"))
        assertNull(JsonText.unescape("\\u12"))
        assertNull(JsonText.unescape("abc\\"))
        assertNull(JsonText.unescape("a\"b"))
    }

    @Test fun aSelectionEscapesUnescapesAndOneUndoRestores() {
        val ed = editor("say \"hi\"")
        ed.setSelectionRegion(0, 4, 0, 8)
        assertTrue(EditOps.jsonEscape(ed))
        assertEquals("say \\\"hi\\\"", ed.text.toString())
        assertEquals("\\\"hi\\\"", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertTrue(EditOps.jsonUnescape(ed))
        assertEquals("say \"hi\"", ed.text.toString())
        ed.undo()
        assertEquals("say \\\"hi\\\"", ed.text.toString())
    }

    @Test fun anInvalidUnescapeLeavesTheBufferAndSelectionAlone() {
        val ed = editor("x \\q y")
        ed.setSelectionRegion(0, 2, 0, 4)
        assertFalse(EditOps.jsonUnescape(ed))
        assertEquals("x \\q y", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals(2, ed.cursor.left)
        assertEquals(4, ed.cursor.right)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: JSON Escape String\", \"\") { editOp { if (!EditOps.jsonEscape(it)) say(\"edit.jsonEscape\", \"No selection or word to escape\") } }"))
        assertTrue(act.contains("Cmd(\"Edit: JSON Unescape String\", \"\") { editOp { if (!EditOps.jsonUnescape(it)) say(\"edit.jsonUnescape\", \"Not valid JSON string escapes\") } }"))
        assertTrue(act.contains("\"edit.jsonEscape\" to { editOp { if (!EditOps.jsonEscape(it)) say(\"edit.jsonEscape\", \"No selection or word to escape\") } }"))
        assertTrue(act.contains("\"edit.jsonUnescape\" to { editOp { if (!EditOps.jsonUnescape(it)) say(\"edit.jsonUnescape\", \"Not valid JSON string escapes\") } }"))
    }
}
