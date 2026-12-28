package app.keyport.ide

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowLog

/**
 * THE SOFT-KEYBOARD SEAM FOR Ctrl+Shift+V, DRIVEN DIRECTLY.
 *
 * A soft keyboard does not go through Activity.dispatchKeyEvent: it calls InputConnection.sendKeyEvent, which the
 * platform dispatches to the target view through InputMethodManager, so the activity's chord dispatcher never sees the
 * key. KpEditor's InputConnection is the only place the app can claim a chord on that route, and until it did, a
 * soft-keyboard Ctrl+Shift+V fell through to the vendored editor, which pastes because EditorKeyEventHandler's
 * Ctrl handler ignores isShiftPressed.
 *
 * WHY THIS EXISTS RATHER THAN A DEVICE ROW: `adb shell input keycombination` and `input keyevent` inject through
 * uinput, so they arrive as hardware events and never touch the InputConnection - a device row would be a check that
 * cannot fail. These cases drive the wrapper itself with a KeyEvent carrying Ctrl and Shift the way an IME delivers
 * one. What they do NOT prove is that a particular real keyboard sends the chord in this shape; that residual is
 * stated rather than papered over.
 *
 * THE FIRST CASE IS THE ONE THAT CAN FAIL, AND IT IS NAMED: `softChordReachesTheHostWithOneCaret`. On the previous
 * code it fails on "the wrapper must offer a ctrl chord to the host in the single-caret editor" (asked 0, expected 1);
 * the other five cases pass on both trees, so a green run of those five is not evidence of this fix. `imeChord` used to
 * be offered only while extra carets were on screen
 * (`active`, KpEditor.kt:35 is `extras.isNotEmpty()`), so in the ordinary single-caret editor the host was never
 * asked and the chord pasted. On that code the first case reds; with the gate removed it greens, and the third and
 * fourth cases pin down what each answer means.
 *
 * WHY THE DECLINED CASES ASSERT THE CLAIM DECISION AND NOTHING AFTER IT. Two earlier versions of them failed in the
 * build, and both failed the same way: they asserted the platform's behaviour at a seam where this app only decides
 * claim or decline. The first put text on the clipboard and looked for a paste - a paste is CodeEditor's, under a real
 * clipboard and a real InputConnection, and nothing here can make CodeEditor.pasteText() run. The second asserted that
 * the wrapper's sendKeyEvent returns true for a declined chord - and BaseInputConnection.sendKeyEvent is:
 *
 *     mIMM.dispatchKeyEventFromInputMethod(mTargetView, event);
 *     return false;
 *
 * false by contract, whatever the view then does with the key. So the declined cases assert the one thing that is
 * theirs: the wrapper answers false, which is the same call that answers true for a claimed chord. An observation that
 * is the same in both states is not evidence - an unchanged buffer was never proof of consumption - and the pair of
 * return values is the only signal here that differs between the two states.
 *
 * THE RESIDUAL, STATED RATHER THAN PAPERED OVER: whether the key then reaches the view is the platform's path, through
 * InputMethodManager to the view, and this class cannot observe it. The device row that presses Ctrl+V covers it; this
 * test does not, and says so.
 */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class PreviewImeChordTest {

    private fun build(initial: String = "# Heading"): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText(initial)
        ed.setTextSize(14f)
        act.setContentView(ed, android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, 900))
        ed.measure(
            android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY),
            android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY)
        )
        ed.layout(0, 0, 1080, 900)
        ed.requestFocus()
        // Sora lays out on a background thread and reports not-editable until it finishes; wait for it, then force the
        // flag if Robolectric never ran the thread. Same wait as BracketImeTest and ImeMcTest.
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) {
            org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10)
        }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        ed.setSelection(0, 0)
        return ed
    }

    /** A key event shaped the way an IME sends one: virtual keyboard device, Ctrl and/or Shift in the meta state. */
    private fun key(action: Int, code: Int = KeyEvent.KEYCODE_V, ctrl: Boolean = true, shift: Boolean = true): KeyEvent {
        var meta = 0
        if (ctrl) meta = meta or KeyEvent.META_CTRL_ON
        if (shift) meta = meta or KeyEvent.META_SHIFT_ON
        return KeyEvent(0L, 0L, action, code, 0, meta)
    }

    private fun clipboard(ed: KpEditor, text: String) {
        (ed.context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager)
            .setPrimaryClip(ClipData.newPlainText("t", text))
    }

    @Test
    fun softChordReachesTheHostWithOneCaret() {
        val ed = build()
        assertEquals("precondition: the ordinary editor has exactly one caret", 0, ed.extras.size)
        var asked = 0
        var code = -1
        var shiftSeen = false
        ed.imeChord = { ev -> asked++; code = ev.keyCode; shiftSeen = ev.isShiftPressed; true }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN))
        assertEquals("the wrapper must offer a ctrl chord to the host in the single-caret editor", 1, asked)
        assertEquals(KeyEvent.KEYCODE_V, code)
        assertTrue("the host must see Shift, or the chord is indistinguishable from paste", shiftSeen)
        assertEquals("a claimed chord types nothing into the buffer", "# Heading", ed.text.toString())
    }

    @Test
    fun theReleaseIsNotOffered() {
        val ed = build()
        var asked = 0
        ed.imeChord = { asked++; true }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN))
        ic.sendKeyEvent(key(KeyEvent.ACTION_UP))
        assertEquals("down only: the release must not be offered a second time", 1, asked)
    }

    @Test
    fun aDeclinedSoftChordIsNotClaimed() {
        val ed = build()
        var asked = 0
        var sawChord = false
        ed.imeChord = { ev -> asked++; sawChord = ev.isShiftPressed && ev.keyCode == KeyEvent.KEYCODE_V; false }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        assertFalse(
            "the wrapper must not claim a chord the host declined",
            ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN))
        )
        assertEquals("the host must be asked exactly once for one press", 1, asked)
        assertTrue("and it must be asked with the chord, not a bare key", sawChord)
    }

    @Test
    fun aClaimedSoftChordPastesNothing() {
        val ed = build()
        clipboard(ed, "PASTED")
        ed.imeChord = { it.isShiftPressed && it.keyCode == KeyEvent.KEYCODE_V }   // the host's own answer
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        // THE RETURN VALUE IS THE EVIDENCE, because it is the one thing that differs between a claimed and a declined
        // chord: the same call returns false when the host declines. The buffer is corroboration and not proof - it is
        // unchanged whether or not the event was consumed - so do not weaken this back to the buffer alone.
        assertTrue("a claimed chord is consumed at the wrapper", ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN)))
        assertEquals("and it must not also paste", "# Heading", ed.text.toString())
    }

    /**
     * THE WITNESS LINE IS PART OF THE FIX, SO IT GETS A CHECK OF ITS OWN.
     *
     * On the hardware route a press always logs a keymap key= line, so a missing line there is NO-SIGNAL. On this route
     * the wrapper is the only place a soft chord can be seen at all: without a line written for every ctrl press, "the
     * host refused it" and "the IME never sent an event" are the same reading - and the person pressing is the user, not
     * a tester. This case reds when someone deletes the line or writes it only on success, which is what makes it a
     * witness rather than decoration.
     */
    @Test
    fun theWitnessLineIsWrittenForAClaimedAndADeclinedChord() {
        val ed = build()
        ShadowLog.clear()
        ed.imeChord = { it.isShiftPressed && it.keyCode == KeyEvent.KEYCODE_V }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN))
        ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN, shift = false))
        val lines = ShadowLog.getLogsForTag("KeyPort").map { it.msg }.filter { it.startsWith("keymap ime key=") }
        assertEquals("one witness per ctrl press, claimed or not - a line only on success cannot tell a refused chord from one that never arrived", 2, lines.size)
        assertEquals("keymap ime key=ctrl+shift+v claimed=true", lines[0])
        assertEquals("keymap ime key=ctrl+v claimed=false", lines[1])
    }

    @Test
    fun plainCtrlVIsStillOfferedAndNotClaimed() {
        val ed = build()
        var asked = 0
        var shiftSeen = true
        ed.imeChord = { ev -> asked++; shiftSeen = ev.isShiftPressed; false }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        assertFalse("a declined plain Ctrl+V must not be claimed either", ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN, shift = false)))
        assertEquals("every ctrl press is offered, so a later chord needs no second hook", 1, asked)
        assertTrue("and the host can tell it is the plain paste chord", !shiftSeen)
    }
}
