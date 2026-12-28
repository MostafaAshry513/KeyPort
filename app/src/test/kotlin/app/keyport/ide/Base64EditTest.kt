package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import java.util.Base64
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * EDIT: BASE64 ENCODE / DECODE - the selection, or the word at the caret when nothing is selected, through UTF-8
 * Base64. Decoding ignores whitespace in a wrapped token, refuses invalid Base64 and refuses bytes that are not valid
 * UTF-8; a failed decode changes neither the buffer nor the selection.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class Base64EditTest {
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

    @Test fun base64RoundTripsUtf8AndDecodeIgnoresWhitespace() {
        val enc = Base64Text.encode("hello مرحبا\nworld")
        assertEquals("hello مرحبا\nworld", Base64Text.decode(enc))
        assertEquals("hello", Base64Text.decode("aGVsbG8="))
        assertEquals("hello world", Base64Text.decode("aGVs\nbG8g d29y bGQ="))
    }

    @Test fun invalidBase64AndNonUtf8BytesAreRefused() {
        assertNull(Base64Text.decode("!!!"))
        assertNull(Base64Text.decode(""))
        // Base64 of the single byte 0xFF is not valid UTF-8.
        assertNull(Base64Text.decode(Base64.getEncoder().encodeToString(byteArrayOf(0xFF.toByte()))))
    }

    @Test fun aSelectionEncodesAndDecodesBackAndUndoRestores() {
        val ed = editor("token: hello world")
        ed.setSelectionRegion(0, 7, 0, 12)
        assertTrue(EditOps.base64Encode(ed))
        assertEquals("token: aGVsbG8= world", ed.text.toString())
        assertEquals("aGVsbG8=", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertTrue(EditOps.base64Decode(ed))
        assertEquals("token: hello world", ed.text.toString())
        ed.undo()
        assertEquals("token: aGVsbG8= world", ed.text.toString())
    }

    @Test fun theWordAtTheCaretIsDecodedWhenNothingIsSelected() {
        // No '=' in the word: MultiOps.wordAt stops at non-word punctuation, and Java's decoder accepts the unpadded form.
        val ed = editor("aGVsbG8 tail")
        ed.setSelection(0, 3)
        assertTrue(EditOps.base64Decode(ed))
        assertEquals("hello tail", ed.text.toString())
        assertEquals("hello", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun anInvalidDecodeLeavesTheBufferAndSelectionAloneAndNoWordIsRefused() {
        val bad = editor("!!! tail")
        bad.setSelection(0, 1)
        assertFalse(EditOps.base64Decode(bad))
        assertEquals("!!! tail", bad.text.toString())
        assertFalse(bad.cursor.isSelected)

        val gaps = editor("a  b")
        gaps.setSelection(0, 2)
        assertFalse(EditOps.base64Encode(gaps))
        assertEquals("a  b", gaps.text.toString())
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Base64 Encode\", \"\") { editOp { if (!EditOps.base64Encode(it)) say(\"edit.base64Encode\", \"No selection or word to encode\") } }"))
        assertTrue(act.contains("Cmd(\"Edit: Base64 Decode\", \"\") { editOp { if (!EditOps.base64Decode(it)) say(\"edit.base64Decode\", \"Not valid Base64 text (UTF-8)\") } }"))
        assertTrue(act.contains("\"edit.base64Encode\" to { editOp { if (!EditOps.base64Encode(it)) say(\"edit.base64Encode\", \"No selection or word to encode\") } }"))
        assertTrue(act.contains("\"edit.base64Decode\" to { editOp { if (!EditOps.base64Decode(it)) say(\"edit.base64Decode\", \"Not valid Base64 text (UTF-8)\") } }"))
    }
}
