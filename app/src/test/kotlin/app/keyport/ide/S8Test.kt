package app.keyport.ide

import android.app.Activity
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S8Test {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun compactFindBarIsOneTightRow() {
        rule.setContent { Box(Modifier.width(800.dp)) { FindBarView("foo", true, "1/2", false, false, null, true) } }
        rule.waitForIdle()
        assertTrue("h=${rule.onRoot().getBoundsInRoot().height}", rule.onRoot().getBoundsInRoot().height <= 30.dp)
    }

    @Test fun findBarCloseButtonCallsOnCloseAndKeepsCompactHeight() {
        var closed = 0
        rule.setContent { Box(Modifier.width(800.dp)) { FindBarView("foo", true, "1/2", false, false, null, true, onClose = { closed++ }) } }
        rule.waitForIdle()
        assertTrue("h=${rule.onRoot().getBoundsInRoot().height}", rule.onRoot().getBoundsInRoot().height <= 30.dp)
        rule.onNodeWithContentDescription("Close find").performClick()
        assertEquals(1, closed)
    }

    @Test fun paletteCloseButtonCallsOnClose() {
        var closed = 0
        rule.setContent { PaletteView("> ", "", false, "", listOf("a", "b"), 0, onClose = { closed++ }) }
        rule.waitForIdle()
        rule.onNodeWithContentDescription("Close palette").performClick()
        assertEquals(1, closed)
    }

    @Test fun paletteRowsAreAtLeast30dpTall() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }

    @Test fun compactFindReplaceBarIsTwoTightRows() {
        rule.setContent { Box(Modifier.width(800.dp)) { FindBarView("foo", true, "1/2", false, false, "bar", true) } }
        rule.waitForIdle()
        assertTrue("h=${rule.onRoot().getBoundsInRoot().height}", rule.onRoot().getBoundsInRoot().height <= 52.dp)
    }

    @Test fun firstMatchAtOrAfterCaretIsOneOfN() {
        val t = "foo bar\nbaz foo"
        val a = FindIndex.firstAtOrAfter(t, "foo", false, true, 0)!!
        assertEquals(0, a.index); assertEquals(2, a.count); assertEquals(0, a.start)    // caret on the first match: 1/2, not 2/2
        val b = FindIndex.firstAtOrAfter(t, "foo", false, true, 1)!!
        assertEquals(1, b.index); assertEquals(12, b.start)
        val c = FindIndex.firstAtOrAfter(t, "foo", false, true, 13)!!
        assertEquals(0, c.index)                                                          // wraps
        assertNull(FindIndex.firstAtOrAfter(t, "zzz", false, true, 0))
        assertNull(FindIndex.firstAtOrAfter(t, "(", true, true, 0))                       // bad regex
        assertEquals(1, FindIndex.firstAtOrAfter("Foo foo", "foo", false, false, 0)!!.count)
        assertEquals(2, FindIndex.firstAtOrAfter("Foo foo", "foo", false, true, 0)!!.count)
    }

    @Test fun compactStatusIsNeverBlank() {
        assertEquals("Plain text  Ln 1, Col 1", StatusLine.compact("", "", 0, false, false, null))
        assertTrue(StatusLine.compact("Python", "Ln 3, Col 4", 2, true, false, "UTF-8").contains("Ln 3, Col 4"))
    }

    @Test fun retryStopsOnSuccessAndGivesUp() {
        val q = ArrayList<Pair<Long, Runnable>>()
        var n = 0
        Retry.until({ d, r -> q.add(d to r) }, listOf(50L, 150L, 400L)) { ++n >= 3 }
        assertEquals(1, n); assertEquals(50L, q.removeAt(0).also { it.second.run() }.first)
        assertEquals(2, n); assertEquals(100L, q.removeAt(0).also { it.second.run() }.first)   // 150 - 50
        assertEquals(3, n); assertTrue(q.isEmpty())
        var m = 0
        val q2 = ArrayList<Runnable>()
        Retry.until({ _, r -> q2.add(r) }, listOf(1L, 2L)) { m++; false }
        while (q2.isNotEmpty()) q2.removeAt(0).run()
        assertEquals(3, m)                                                                    // now + 2 retries, then stops
    }

    @Test fun editorHandsKeyboardTextToTheTerminalWhileItOwnsFocus() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText("x = 1"); act.setContentView(ed); ed.isEditable = true; ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(600, android.view.View.MeasureSpec.EXACTLY)); ed.layout(0, 0, 1080, 600); org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle(); ed.requestFocus()
        // Sora lays out on a background thread and reports not-editable until that thread's completion callback
        // runs; the callback posts setLayoutBusy(false) to the main handler. idle() above runs only what is already
        // queued, so without this wait the assert below races the layout task - run 47753286868 read editable=false
        // one statement after the line above set it true, while 52c79d3e3 read true with the same app sources.
        // Same bounded wait the five other tests that read isEditable() use (ImeMcTest, FoldGitScrollTest,
        // ArabicInputTest, S10Test, BracketImeTest). The fallback is deliberately not theirs - see below.
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) {
            // DELIBERATELY NOT the siblings' fallback, and this is the one place this test diverges from them: they
            // force setLayoutBusy(false) when the wait runs out, which turns a genuine stall into a pass. This one
            // leaves the flag alone, prints what the editor is doing, and lets the assert below fail on it - a stall
            // here is a fact about the editor, not an inconvenience to clear away.
            println("S8: layoutBusy never cleared in 3000ms; getEditable=${ed.getEditable()} isEditable=${ed.isEditable} formatting=${ed.isFormatting()} enabled=${ed.isEnabled}")
        }
        val got = ArrayList<String>(); val keys = ArrayList<Int>()
        var terminal = true
        ed.terminalOwnsFocus = { terminal }
        ed.redirectText = { t -> if (terminal) { got.add(t.toString()); true } else false }
        ed.redirectKey = { k -> if (terminal) { keys.add(k.keyCode); true } else false }
        assertTrue("editable=${ed.isEditable} enabled=${ed.isEnabled}", ed.isEditable && ed.isEnabled)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("e", 1)
        ic.setComposingText("c", 1); ic.finishComposingText()
        ic.sendKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.KEYCODE_ENTER))
        assertEquals(listOf("e", "c"), got); assertEquals(listOf(android.view.KeyEvent.KEYCODE_ENTER), keys)
        assertEquals("x = 1", ed.text.toString())
        terminal = false
        ic.commitText("Z", 1)
        assertTrue("editor types normally once it owns focus: ${ed.text}", ed.text.toString().contains("Z"))
    }
}
