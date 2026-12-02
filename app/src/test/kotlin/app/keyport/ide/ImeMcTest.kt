package app.keyport.ide

import android.app.Activity
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Soft-keyboard input reaches every caret while extra carets are active (IME-MC). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class ImeMcTest {
    private fun build(): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText("ab\ncd"); ed.setTextSize(14f)
        act.setContentView(ed, android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, 900))
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 900)
        ed.requestFocus()
        // Sora lays out on a background thread and reports not-editable until it finishes;
        // wait for it, then force-clear the flag if Robolectric never ran the thread.
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        ed.setSelection(0, 2)
        ed.addCaretLine(true)
        return ed
    }

    @Test
    fun shiftLeftGrowsPrimaryAndExtraEqually() {
        val ed = build()
        ed.setSelection(0, 2); ed.setSelection(2, 2)
        ed.setText("abcdef\nabcdef")
        ed.setSelection(6, 6)
        ed.addCaretLine(true)
        for (n in 1..4) {
            ed.move('L', true)
            val c = ed.cursor
            assertEquals("primary len after $n", n, c.right - c.left)
            assertEquals("extra len after $n", n, ed.extras.single().end - ed.extras.single().start)
        }
    }

    @Test
    fun extrasChangeNotifiesStatus() {
        val ed = build()
        var n = 0
        ed.onExtrasChanged = { n++ }
        ed.clearExtras()
        assertEquals(1, n)
        assertEquals(0, ed.extras.size)
    }

    @Test
    fun commitTextTypesAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("x", 1)
        assertEquals("abx\ncdx", ed.text.toString())
    }

    @Test
    fun composingThenCommitTypesAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.setComposingText("h", 1)
        ic.setComposingText("he", 1)
        ic.commitText("he", 1)
        assertEquals("abhe\ncdhe", ed.text.toString())
    }

    @Test
    fun abandonedCompositionDoesNotDeleteUserText() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.setComposingText("hel", 1)
        assertEquals("abhel\ncdhel", ed.text.toString())
        // Tap elsewhere: the composition is abandoned and extras drop. The next word must not be diffed against the stale composition.
        ed.setSelection(1, 5)
        ic.commitText("world", 1)
        assertEquals("abhel\ncdhelworld", ed.text.toString())
    }

    @Test
    fun keyboardRestartClearsComposingState() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.setComposingText("hel", 1)
        // Keyboard hidden/switched mid-word: the composition is finished without committing.
        ic.finishComposingText()
        ed.setSelection(1, 5)
        ic.commitText("world", 1)
        assertEquals("abhel\ncdhelworld", ed.text.toString())
    }

    @Test
    fun deleteSurroundingBackspacesAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("x", 1)
        ic.deleteSurroundingText(1, 0)
        assertEquals("ab\ncd", ed.text.toString())
    }

    @Test
    fun delKeyEventBackspacesAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("x", 1)
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL))
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_DEL))
        assertEquals("ab\ncd", ed.text.toString())
    }

    @Test
    fun composingWithEmojiRetypesByCodePoints() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.setComposingText("x\uD83D\uDE00", 1)
        ic.setComposingText("x", 1)
        ic.commitText("x", 1)
        assertEquals("abx\ncdx", ed.text.toString())
    }

    @Test
    fun autocorrectRegionThenCommitFixesEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("teh", 1)
        // Gboard marks the word as composing, then commits the correction.
        ic.setComposingRegion(2, 5)
        ic.commitText("the", 1)
        assertEquals("abthe\ncdthe", ed.text.toString())
    }

    @Test
    fun extrasDroppedMidComposingDoNotDuplicateTheWord() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.setComposingText("he", 1)
        ed.clearExtras()
        ic.commitText("he", 1)
        assertEquals("abhe\ncdhe", ed.text.toString())
    }

    @Test
    fun enterKeyEventNewlinesAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ENTER))
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_ENTER))
        assertEquals("ab\n\ncd\n", ed.text.toString())
    }

    @Test
    fun letterKeyEventsTypeAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_X))
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_X))
        assertEquals("abx\ncdx", ed.text.toString())
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_SPACE))
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_SPACE))
        assertEquals("abx \ncdx ", ed.text.toString())
    }

    @Test
    fun tabKeyEventTypesTheIndentUnitAtEveryCaret() {
        val ed = build()
        IndentStyle.insertSpaces = true; IndentStyle.tabSize = 4
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_TAB))
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_TAB))
        assertEquals("ab    \ncd    ", ed.text.toString())
    }

    @Test
    fun multipleKeyEventCharactersTypeAtEveryCaret() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(KeyEvent(0L, "yz", 0, 0))
        assertEquals("abyz\ncdyz", ed.text.toString())
    }

    @Test
    fun staleAltMetaOnASoftKeyboardEventStillTypes() {
        val ed = build()
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        // Gboard stamps events with the last hardware chord's Alt state (seen on device after Alt+Down).
        ic.sendKeyEvent(KeyEvent(0L, 0L, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_X, 0, KeyEvent.META_ALT_ON, android.view.KeyCharacterMap.VIRTUAL_KEYBOARD, 0))
        ic.sendKeyEvent(KeyEvent(0L, 0L, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_X, 0, KeyEvent.META_ALT_ON, android.view.KeyCharacterMap.VIRTUAL_KEYBOARD, 0))
        assertEquals("abx\ncdx", ed.text.toString())
    }
}
