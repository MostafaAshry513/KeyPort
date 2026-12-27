package app.keyport.ide

import android.os.SystemClock
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Alt+Click toggles a caret on the same line, on a real device (report 2026-12-26-7622f097, features/main 7622f097).
 *
 * The JVM test SameLineCaretTest dispatches the same MotionEvent on Robolectric; this is the device-side half, run by
 * tools/qa/alt_click_rows.sh through `am instrument`. It exists because the device QA row cannot be driven with adb:
 * `adb shell input` sends a keyevent's down and up together and cannot hold Alt across a tap, so a tap injected from
 * adb never carries META_ALT_ON and the Alt+Click handler never runs.
 *
 * The handler is KpEditor.onTouchEvent (KpEditor.kt:958): a DOWN with META_ALT_ON owns the gesture and only its UP,
 * within touch slop, calls offsetAt(e.x, e.y) and toggleCaret(offset). The points here are the editor's own
 * getCharOffsetX/getCharOffsetY, the same ones SameLineCaretTest uses.
 */
@RunWith(AndroidJUnit4::class)
class AltClickCaretAndroidTest {

    private fun editor(text: String): Pair<ActivityScenario<MainActivity>, KpEditor> {
        val sc = ActivityScenario.launch(MainActivity::class.java)
        var ed: KpEditor? = null
        sc.onActivity { act ->
            val e = KpEditor(act)
            e.setTextSize(14f)
            e.setText(text)
            act.setContentView(e)
            ed = e
        }
        val e = ed!!
        val inst = InstrumentationRegistry.getInstrumentation()
        inst.waitForIdleSync()
        val deadline = SystemClock.uptimeMillis() + 5000
        var w = 0
        while (SystemClock.uptimeMillis() < deadline) {
            sc.onActivity { w = e.width }
            if (w > 0) break
            Thread.sleep(20)
        }
        assertTrue("the editor was measured and laid out (width $w)", w > 0 && e.height > 0)
        return Pair(sc, e)
    }

    private fun point(ed: KpEditor, line: Int, column: Int): Pair<Float, Float> {
        val len = ed.text.getColumnCount(line)
        val x = if (column < len) {
            val x0 = ed.getCharOffsetX(line, column)
            val x1 = ed.getCharOffsetX(line, column + 1)
            x0 + (x1 - x0) * 0.25f
        } else {
            ed.getCharOffsetX(line, column) - ed.rowHeight * 0.1f
        }
        return Pair(x, ed.getCharOffsetY(line, column) - ed.rowHeight * 0.5f)
    }

    private fun dispatch(ed: KpEditor, vararg ev: MotionEvent) {
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            for (m in ev) assertTrue("the Alt+Click event is consumed (action ${m.actionMasked})", ed.dispatchTouchEvent(m))
        }
        for (m in ev) m.recycle()
    }

    private fun altClick(ed: KpEditor, line: Int, column: Int) {
        val (x, y) = point(ed, line, column)
        val t = SystemClock.uptimeMillis()
        val meta = KeyEvent.META_ALT_ON
        dispatch(
            ed,
            MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x, y, meta),
            MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, x, y, meta),
        )
    }

    @Test
    fun altClickAddsASecondCaretOnTheSameLineAndTypingReachesBoth() {
        val (sc, ed) = editor("abcdef")
        try {
            InstrumentationRegistry.getInstrumentation().runOnMainSync { ed.setSelection(0, 2) }
            altClick(ed, 0, 5)
            assertEquals("one extra caret at the clicked offset", listOf(Sel(5, 5)), ed.extras)
            assertEquals("the primary caret did not move", 2, ed.cursor.left)
            InstrumentationRegistry.getInstrumentation().runOnMainSync { ed.type("x") }
            assertEquals("both carets wrote: two x in '$ed.text'", 2, ed.text.toString().count { it == 'x' })
        } finally {
            sc.close()
        }
    }

    @Test
    fun altClickOnTheOnlyCaretRefusesAndNamesTheReason() {
        val (sc, ed) = editor("abcdef")
        var msg: String? = null
        try {
            InstrumentationRegistry.getInstrumentation().runOnMainSync {
                ed.setSelection(0, 5)
                ed.onCaretRefused = { msg = it }
            }
            altClick(ed, 0, 5)
            assertEquals("no extra caret is added", 0, ed.extras.size)
            assertEquals("the refusal names the reason", "the last caret stays", msg)
        } finally {
            sc.close()
        }
    }

    @Test
    fun altClickInsideASelectionRefusesAndNamesTheReason() {
        val (sc, ed) = editor("abcdef")
        var msg: String? = null
        try {
            InstrumentationRegistry.getInstrumentation().runOnMainSync {
                ed.setSelectionRegion(0, 0, 0, 3)
                ed.onCaretRefused = { msg = it }
            }
            altClick(ed, 0, 1)
            assertEquals("no extra caret is added inside a selection", 0, ed.extras.size)
            assertEquals("the refusal names the reason", "the click is inside a selection", msg)
        } finally {
            sc.close()
        }
    }

    @Test
    fun altDragDoesNotToggleACaret() {
        val (sc, ed) = editor("abcdef")
        try {
            InstrumentationRegistry.getInstrumentation().runOnMainSync { ed.setSelection(0, 2) }
            val (x, y) = point(ed, 0, 5)
            val t = SystemClock.uptimeMillis()
            val meta = KeyEvent.META_ALT_ON
            dispatch(
                ed,
                MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x, y, meta),
                MotionEvent.obtain(t, t + 20, MotionEvent.ACTION_MOVE, x + ed.rowHeight * 2, y, meta),
                MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, x + ed.rowHeight * 2, y, meta),
            )
            assertEquals("a drag with Alt held toggles no caret", 0, ed.extras.size)
        } finally {
            sc.close()
        }
    }

    /**
     * Word wrap: the logical line is one line, the visual rows are several (report 2026-12-27-524622f7,
     * ALT-CLICK-CARET-WRAP). offsetAt (KpEditor.kt:439) hit-tests getPointPositionOnScreen(x, y), which for the
     * wrapped layout answers a logical line/column; the click point here is the editor's own getCharOffsetX/
     * getCharOffsetY for column col, which on WordwrapLayout lies on the wrapped row that holds that column. The row
     * cannot be driven from adb (Alt cannot be held across a tap) and cannot be laid out under Robolectric (the report's
     * probe kept one row, layoutH=35 for 400 chars), so this device-side case is the only check for it.
     */
    @Test
    fun altClickInAWrappedRowPlacesTheCaretUnderTheFinger() {
        val text = (1..80).joinToString(" ") { "word%02d".format(it) }
        val (sc, ed) = editor(text)
        val inst = InstrumentationRegistry.getInstrumentation()
        try {
            inst.runOnMainSync {
                ed.setWordwrap(true, true, true)
                ed.setSelection(0, 0)
            }
            inst.waitForIdleSync()
            var rows = 0
            val deadline = SystemClock.uptimeMillis() + 5000
            while (SystemClock.uptimeMillis() < deadline) {
                sc.onActivity { rows = ed.layout?.rowCount ?: 0 }
                if (rows > 1) break
                Thread.sleep(20)
            }
            assertTrue("word wrap laid the long line out on more than one row (rows=$rows)", rows > 1)
            val col = text.indexOf("word40")
            assertTrue("the fixture carries word40", col > 0)
            val (x, y) = point(ed, 0, col)
            assertTrue("the click point is on a wrapped row below the first (y=$y)", y > ed.getCharOffsetY(0, 0) - ed.rowHeight * 1.5f)
            val t = SystemClock.uptimeMillis()
            val meta = KeyEvent.META_ALT_ON
            dispatch(
                ed,
                MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x, y, meta),
                MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, x, y, meta),
            )
            assertEquals("one extra caret at the wrapped row's character", 1, ed.extras.size)
            val at = ed.extras[0].start
            assertTrue("the caret landed under the finger at offset $col, not at the start of the logical line (got $at)",
                Math.abs(at - col) <= 2)
        } finally {
            sc.close()
        }
    }
}
