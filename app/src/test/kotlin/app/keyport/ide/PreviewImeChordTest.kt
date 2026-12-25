package app.keyport.ide

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import org.junit.Assert.assertEquals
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
 * A soft keyboard does not go through Activity.dispatchKeyEvent: it calls InputConnection.sendKeyEvent, which lands
 * on the view (BaseInputConnection dispatches to the target view), so the activity's chord dispatcher never sees the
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
 * THE FIRST CASE IS THE ONE THAT CAN FAIL. `imeChord` used to be offered only while extra carets were on screen
 * (`active`, KpEditor.kt:35 is `extras.isNotEmpty()`), so in the ordinary single-caret editor the host was never
 * asked and the chord pasted. On that code the first case reds; with the gate removed it greens, and the third and
 * fourth cases pin down what each answer means.
 *
 * WHY THE DECLINED CASES ASSERT A HAND-OFF AND NOT A PASTE. The first version of them asserted that a declined chord
 * pastes - the defect the claim exists for - by putting text on the clipboard and looking for it in the buffer. Both
 * failed in build 51761968954 (PreviewImeChordTest.kt:113 and :163) on a tree where every other case passed, and the
 * reason is that a paste is the vendored editor's behaviour under a real clipboard and a real InputConnection, not this
 * wrapper's: nothing in this test can make `CodeEditor.pasteText()` run, and asserting it tested sora under Robolectric
 * rather than the app. What the app owns at this seam is the hand-off - a declined chord must reach the editor, a
 * claimed one must not - so that is what is asserted, through the view's own key listener, which sees the event only if
 * the wrapper passed it on. The paste itself is the editor's, and it is covered where it can be: on a device.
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
    fun aDeclinedSoftChordReachesTheEditor() {
        val ed = build()
        ed.imeChord = { false }   // the host answers nothing: this is the route before the claim existed
        var seen: KeyEvent? = null
        // THE LISTENER CONSUMES, and that is the point: the wrapper's return value is then evidence that it called
        // super, because nothing else in this test can make sendKeyEvent return true. A listener that returned false
        // would leave a test that passes whether or not the event ever reached the editor.
        ed.setOnKeyListener { _, _, ev -> seen = ev; true }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        val handed = ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN))
        assertTrue("a declined chord must be handed to the editor, not swallowed at the wrapper", handed)
        val got = seen   // a local copy: a captured var cannot be smart-cast after the null check
        assertEquals(
            "and it must arrive as the chord, not as a bare key",
            KeyEvent.KEYCODE_V, got?.keyCode ?: -1
        )
        assertTrue(
            "carrying Ctrl and Shift, or the editor cannot tell the chord from a plain paste",
            got != null && got.isCtrlPressed && got.isShiftPressed
        )
    }

    @Test
    fun aClaimedSoftChordPastesNothing() {
        val ed = build()
        clipboard(ed, "PASTED")
        ed.imeChord = { it.isShiftPressed && it.keyCode == KeyEvent.KEYCODE_V }   // the host's own answer
        var seen: KeyEvent? = null
        ed.setOnKeyListener { _, _, ev -> seen = ev; true }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        // AN OBSERVATION THAT IS THE SAME IN BOTH STATES IS NOT EVIDENCE. An unchanged buffer was the whole proof here
        // before, and the buffer is unchanged whether or not the event was consumed - so the proof is the listener not
        // seeing it, which differs between the two states by construction. Do not weaken this back to the buffer.
        assertTrue("a claimed chord is consumed at the wrapper", ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN)))
        assertTrue("and it must not reach the editor at all", seen == null)
        assertEquals("a claimed chord must not also paste", "# Heading", ed.text.toString())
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
    fun plainCtrlVIsStillOfferedAndReachesTheEditor() {
        val ed = build()
        var asked = 0
        var shiftSeen = true
        ed.imeChord = { ev -> asked++; shiftSeen = ev.isShiftPressed; false }
        var seen: KeyEvent? = null
        ed.setOnKeyListener { _, _, ev -> seen = ev; true }
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        assertTrue("a declined plain Ctrl+V is handed to the editor", ic.sendKeyEvent(key(KeyEvent.ACTION_DOWN, shift = false)))
        assertEquals("every ctrl press is offered, so a later chord needs no second hook", 1, asked)
        assertTrue("and the host can tell it is the plain paste chord", !shiftSeen)
        assertEquals(
            "a declined plain Ctrl+V still reaches the editor, where the paste lives",
            KeyEvent.KEYCODE_V, seen?.keyCode ?: -1
        )
    }
}
