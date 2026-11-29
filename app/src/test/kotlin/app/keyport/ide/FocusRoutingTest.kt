package app.keyport.ide

import android.app.Activity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.LinearLayout
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** One focus owner: whichever view has Android focus gets text AND Enter/Backspace through its own input connection. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class FocusRoutingTest {
    private fun enter(ic: android.view.inputmethod.InputConnection, kc: Int) {
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, kc)); ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, kc))
    }

    private fun build(): Triple<KpEditor, TerminalPane, Activity> {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText("x = 1"); ed.setTextSize(14f)
        val tp = TerminalPane(act, SshVault(act))
        val col = LinearLayout(act).apply { orientation = LinearLayout.VERTICAL }
        col.addView(ed, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 600))
        col.addView(tp, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 700))
        act.setContentView(col)
        col.measure(View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1300, View.MeasureSpec.EXACTLY))
        col.layout(0, 0, 1080, 1300)
        return Triple(ed, tp, act)
    }

    @Test fun terminalFocusedTextEnterBackspaceAllGoToTerminal() {
        val (ed, tp, act) = build()
        tp.requestFocus()
        assertTrue(tp.hasFocus()); assertTrue(!ed.hasFocus())
        val ic = tp.onCreateInputConnection(EditorInfo())
        ic.commitText("ls", 1)
        ic.commitText("x", 1)
        enter(ic, KeyEvent.KEYCODE_DEL)
        assertEquals("ls", tp.pendingLine)
        enter(ic, KeyEvent.KEYCODE_ENTER)
        assertEquals("enter submitted the line in the terminal", "", tp.pendingLine)
        assertEquals("editor untouched", "x = 1", ed.text.toString())
        tp.measure(View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(700, View.MeasureSpec.EXACTLY))
        (tp.parent as View).captureRoboImage("build/screenshots/focus_terminal.png")
    }

    @Test fun editorFocusedTextGoesToEditorNotTerminal() {
        val (ed, tp, act) = build()
        ed.requestFocus()
        assertTrue(ed.hasFocus()); assertTrue(!tp.hasFocus())
        val ic = ed.onCreateInputConnection(EditorInfo())
        if (ic != null) { ic.commitText("ls", 1); assertTrue(ed.text.toString().contains("ls")) }
        assertEquals("terminal got nothing", "", tp.pendingLine)
        (ed.parent as View).captureRoboImage("build/screenshots/focus_editor.png")
    }

    @Test fun switchingTerminalsMovesInputToTheNewOne() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val a = TerminalPane(act, SshVault(act)); val b = TerminalPane(act, SshVault(act))
        val col = LinearLayout(act).apply { orientation = LinearLayout.VERTICAL }
        col.addView(a, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 400))
        act.setContentView(col)
        a.requestFocus()
        a.onCreateInputConnection(EditorInfo()).commitText("one", 1)
        // Ctrl+PgDn: the host swaps the pane and calls goFocus(TERMINAL) -> requestFocus on the new view
        col.removeView(a); col.addView(b, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 400))
        b.requestFocus()
        assertTrue(b.hasFocus()); assertTrue(!a.hasFocus())
        b.onCreateInputConnection(EditorInfo()).commitText("two", 1)
        assertEquals("one", a.pendingLine); assertEquals("two", b.pendingLine)
        // and back (Ctrl+PgUp)
        col.removeView(b); col.addView(a, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 400))
        a.requestFocus()
        a.onCreateInputConnection(EditorInfo()).commitText("!", 1)
        assertEquals("one!", a.pendingLine); assertEquals("two", b.pendingLine)
    }

    @Test fun touchOnAPaneMovesAppFocusToThatPane() {
        val (ed, tp, act) = build()
        var terminal = true
        var mode = true
        FocusSync.install(act.window.decorView, { mode }) { terminal = it }
        ed.requestFocus()
        assertEquals("tap editor while terminal owned focus", false, terminal)
        tp.requestFocus()
        assertEquals("tap terminal", true, terminal)
        mode = false // palette open: focus changes must not flip the pane
        ed.requestFocus()
        assertEquals(true, terminal)
    }

    @Test fun touchingTheEditorGutterTakesFocusFromTheTerminal() {
        val (ed, tp, _) = build()
        tp.requestFocus()
        assertTrue(tp.hasFocus())
        val t = android.os.SystemClock.uptimeMillis()
        ed.dispatchTouchEvent(android.view.MotionEvent.obtain(t, t, android.view.MotionEvent.ACTION_DOWN, 5f, 5f, 0))
        assertTrue("editor focused after touch", ed.hasFocus())
    }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class ImeBridgeTest {
    private fun bridge(): Triple<ImeBridge, StringBuilder, IntArray> {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val b = ImeBridge(act)
        val text = StringBuilder(); val c = IntArray(2)
        b.onText = { text.append(it) }; b.onDelete = { c[0]++ }; b.onEnter = { c[1]++ }
        return Triple(b, text, c)
    }

    @Test fun softKeyboardTextArabicBackspaceAndEnterReachTheBar() {
        val (b, text, c) = bridge()
        val ic = b.onCreateInputConnection(EditorInfo())
        ic.commitText("ab", 1)
        ic.commitText("\u0645\u0631\u062d\u0628\u0627", 1)
        ic.deleteSurroundingText(1, 0)
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL))
        ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ENTER))
        ic.performEditorAction(EditorInfo.IME_ACTION_DONE)
        assertEquals("ab\u0645\u0631\u062d\u0628\u0627", text.toString())
        assertEquals(2, c[0]); assertEquals(2, c[1])
    }

    @Test fun composingTextIsDeliveredOnceOnFinish() {
        val (b, text, _) = bridge()
        val ic = b.onCreateInputConnection(EditorInfo())
        ic.setComposingText("he", 1); ic.setComposingText("hel", 1)
        assertEquals("", text.toString())
        ic.finishComposingText(); ic.finishComposingText()
        assertEquals("hel", text.toString())
        ic.setComposingText("x", 1); ic.commitText("xy", 1)
        assertEquals("helxy", text.toString())
    }

    @Test fun newlineInsideCommittedTextIsEnter() {
        val (b, text, c) = bridge()
        b.onCreateInputConnection(EditorInfo()).commitText("a\nb", 1)
        assertEquals("ab", text.toString()); assertEquals(1, c[1])
    }

    @Test fun gotoAcceptsDigitsOnly() {
        assertEquals("123", gotoDigits("1a2 3\u0664"))
        val (b, _, _) = bridge(); b.numeric = true
        val ei = EditorInfo(); b.onCreateInputConnection(ei)
        assertEquals(android.text.InputType.TYPE_CLASS_NUMBER, ei.inputType)
    }

    @Test fun isATextEditorAndFocusable() {
        val (b, _, _) = bridge()
        assertTrue(b.onCheckIsTextEditor()); assertTrue(b.isFocusable)
    }
}
