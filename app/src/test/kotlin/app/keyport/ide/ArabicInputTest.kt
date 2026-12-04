package app.keyport.ide

import android.app.Activity
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import androidx.compose.runtime.MutableState
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Arabic text through the app's own IME plumbing.
 *
 * NOT THE SOFT-KEYBOARD PATH: these rows feed text into the input connections the soft keyboard talks to, which is
 * the same code an IME calls, but nothing here proves that a keyboard layout produced the text. On the QA runner
 * there is no Arabic layout to type with (only Gboard, with no Arabic subtype enabled, and adb cannot inject
 * non-ASCII), so the soft-keyboard path itself is covered only by the MANUAL row AR-SOFTKEY-HAND on the real device.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class ArabicInputTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)
    @Suppress("UNCHECKED_CAST")
    private fun queryOf(a: MainActivity): String = (field(a, "query\$delegate") as MutableState<String>).value
    private fun key(code: Int, meta: Int = 0) {
        val a = rule.activity
        rule.runOnUiThread {
            val t = android.os.SystemClock.uptimeMillis()
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0, meta))
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0, meta))
        }
        rule.waitForIdle()
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofSeconds(1))
    }
    private val CTRL = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
    private val CTRL_SHIFT = CTRL or KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON

    private fun editor(text: String): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText(text); act.setContentView(ed)
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(600, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 600)
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        return ed
    }

    /**
     * AR-EDITOR-ARABIC (NOT THE SOFT-KEYBOARD PATH): the editor's input connection commits five Arabic letters, the
     * caret lands after the last one, one Backspace removes exactly one letter (not a partial or a double), and undo
     * brings the letter back.
     */
    @Test fun arabicThroughTheEditorInputConnection() {
        val ed = editor("x = 1")
        val ic = ed.onCreateInputConnection(EditorInfo())
        assertNotNull("the editor exposes an input connection", ic)
        ed.setSelection(0, 5)
        assertEquals(5, ed.cursor.leftColumn)
        ic!!.commitText("مرحبا", 1)
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        assertEquals("x = 1مرحبا", ed.text.getLineString(0))
        assertEquals("the caret sits after the last Arabic letter, one column per letter", 10, ed.cursor.leftColumn)
        ic.deleteSurroundingText(1, 0)
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        assertEquals("x = 1مرحب", ed.text.getLineString(0))
        assertEquals(9, ed.cursor.leftColumn)
        ed.undo()
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        assertEquals("undo brings the deleted letter back", "x = 1مرحبا", ed.text.getLineString(0))
    }

    /**
     * AR-BRIDGE-ARABIC (NOT THE SOFT-KEYBOARD PATH): the palette's bridge is the view the soft keyboard types into
     * while the palette is open. One commit of five Arabic letters fills the query exactly, a second commit appends,
     * and the same text delivered in two halves gives the same query, so an IME batch boundary cannot lose a letter.
     */
    @Test fun arabicThroughThePaletteBridge() {
        val a = rule.activity
        rule.waitForIdle()
        key(KeyEvent.KEYCODE_P, CTRL_SHIFT)
        rule.waitForIdle()
        val bridge = field(a, "imeBridge") as ImeBridge?
        assertNotNull("the palette bridge owns the IME while the palette is open", bridge)
        val ic = bridge!!.onCreateInputConnection(EditorInfo())
        assertNotNull("the bridge exposes an input connection", ic)
        ic!!.commitText("مرحبا", 1)
        rule.waitForIdle()
        assertEquals("one commit fills the query exactly", "مرحبا", queryOf(a))
        ic.commitText("بكم", 1)
        rule.waitForIdle()
        assertEquals("a second commit appends", "مرحبابكم", queryOf(a))
        // the same text in two halves, from a clean query (Ctrl+A then Backspace empties the palette field)
        key(KeyEvent.KEYCODE_A, CTRL)
        key(KeyEvent.KEYCODE_DEL)
        rule.waitForIdle()
        assertEquals("the query is clear before the split commit", "", queryOf(a))
        ic.commitText("مرح", 1)
        rule.waitForIdle()
        ic.commitText("با", 1)
        rule.waitForIdle()
        assertEquals("a split IME batch loses no letter", "مرحبا", queryOf(a))
    }
}
