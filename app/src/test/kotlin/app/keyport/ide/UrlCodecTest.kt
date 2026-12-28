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
 * EDIT: URL ENCODE / DECODE - RFC 3986 percent-encoding over UTF-8 for the selection (or word at the caret).
 *
 * Space encodes to %20 (not +), unreserved characters stay literal, decode leaves + literal, invalid/truncated
 * percent sequences and non-UTF-8 bytes are refused with null, and an invalid decode leaves the buffer and selection
 * untouched. The palette rows name the failures out loud.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class UrlCodecTest {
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

    @Test fun encodingUsesUppercasePercentBytesAndKeepsUnreservedCharacters() {
        assertEquals("hello%20world", UrlText.encode("hello world"))
        assertEquals("AZaz09-._~", UrlText.encode("AZaz09-._~"))
        assertEquals("a%2Fb%3Fc%3D1%26x%3D2", UrlText.encode("a/b?c=1&x=2"))
    }

    @Test fun decodeAndEncodeRoundTripUtf8AndDecodeLeavesPlusLiteral() {
        val text = "a b/c?d=1&é😀\nline2"
        assertEquals(text, UrlText.decode(UrlText.encode(text)))
        assertEquals("hello world", UrlText.decode("hello%20world"))
        assertEquals("مرحبا", UrlText.decode("%D9%85%D8%B1%D8%AD%D8%A8%D8%A7"))
        assertEquals("a+b", UrlText.decode("a+b"))
    }

    @Test fun invalidPercentSequencesAndNonUtf8BytesAreRefused() {
        assertNull(UrlText.decode("%ZZ"))
        assertNull(UrlText.decode("%2"))
        assertNull(UrlText.decode("abc%"))
        assertNull(UrlText.decode("%FF"))
    }

    @Test fun aSelectionEncodesAndDecodesBackAndUndoRestores() {
        val ed = editor("q=a b")
        ed.setSelectionRegion(0, 2, 0, 5)
        assertTrue(EditOps.urlEncode(ed))
        assertEquals("q=a%20b", ed.text.toString())
        assertEquals("a%20b", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertTrue(EditOps.urlDecode(ed))
        assertEquals("q=a b", ed.text.toString())
        ed.undo()
        assertEquals("q=a%20b", ed.text.toString())
    }

    @Test fun anInvalidDecodeLeavesTheBufferAndSelectionAlone() {
        val ed = editor("x %ZZ y")
        ed.setSelectionRegion(0, 2, 0, 5)
        assertFalse(EditOps.urlDecode(ed))
        assertEquals("x %ZZ y", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals(2, ed.cursor.left)
        assertEquals(5, ed.cursor.right)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: URL Encode\", \"\") { editOp { if (!EditOps.urlEncode(it)) say(\"edit.urlEncode\", \"No selection or word to encode\") } }"))
        assertTrue(act.contains("Cmd(\"Edit: URL Decode\", \"\") { editOp { if (!EditOps.urlDecode(it)) say(\"edit.urlDecode\", \"Not valid URL percent-encoding (UTF-8)\") } }"))
        assertTrue(act.contains("\"edit.urlEncode\" to { editOp { if (!EditOps.urlEncode(it)) say(\"edit.urlEncode\", \"No selection or word to encode\") } }"))
        assertTrue(act.contains("\"edit.urlDecode\" to { editOp { if (!EditOps.urlDecode(it)) say(\"edit.urlDecode\", \"Not valid URL percent-encoding (UTF-8)\") } }"))
    }
}
