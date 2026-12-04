package app.keyport.ide

import android.app.Activity
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S10Test {
    private fun editor(text: String): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText(text); act.setContentView(ed)
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(600, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 600)
        // Sora builds its line layout on a background thread: idle the main looper until it is editable, else early edits hit an empty layout (AIOOBE flake).
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        return ed
    }

    @Test fun indentMovesTheCaretWithItsText() {
        val ed = editor("x = 1\n\ny = 2")
        ed.setSelection(0, 1); IndentCaret.apply(ed, false)
        assertEquals("    x = 1", ed.text.getLineString(0)); assertEquals(0, ed.cursor.leftLine); assertEquals("Col 6", "Col " + (ed.cursor.leftColumn + 1))
        ed.setSelection(2, 0); IndentCaret.apply(ed, false)
        assertEquals("    y = 2", ed.text.getLineString(2)); assertEquals(4, ed.cursor.leftColumn)       // caret at column 0 follows the indent
        ed.setSelection(1, 0); IndentCaret.apply(ed, false)
        assertEquals("", ed.text.getLineString(1)); assertEquals(0, ed.cursor.leftColumn)               // empty lines stay empty
    }

    @Test fun outdentAndSelection() {
        val ed = editor("    a\n    b")
        ed.setSelection(0, 5); IndentCaret.apply(ed, true)
        assertEquals("a", ed.text.getLineString(0)); assertEquals(1, ed.cursor.leftColumn)
        ed.setSelection(1, 1); IndentCaret.apply(ed, true)
        assertEquals("b", ed.text.getLineString(1)); assertEquals(0, ed.cursor.leftColumn)               // caret inside the removed spaces goes to 0
        // selections are covered through the per-line widths (the renderer needs a real draw pass for a ranged edit)
        assertEquals(listOf(4, 0, 4), listOf("a", "", "c").map { IndentCaret.delta(it, false) })
        assertEquals(listOf(-4, -2, 0, -1), listOf("    a", "  b", "c", "\td").map { IndentCaret.delta(it, true) })
    }

    @Test fun squeezeRules() {
        // phone landscape with keyboard: squeezed
        assertTrue(Squeeze.squeezed(true, false, 360, 802))
        // tall landscape (AVD / tablet) with keyboard: squeezed too, this was the 22% case
        assertTrue(Squeeze.squeezed(true, false, 540, 960))
        // portrait with keyboard and a tall window keeps the terminal and status line
        assertFalse(Squeeze.squeezed(true, false, 800, 400))
        // terminal focus, or no keyboard, never squeezes
        assertFalse(Squeeze.squeezed(true, true, 360, 802)); assertFalse(Squeeze.squeezed(false, false, 360, 802))
        assertTrue(Squeeze.compactFind(true, 540, 960)); assertFalse(Squeeze.compactFind(false, 540, 960)); assertFalse(Squeeze.compactFind(true, 800, 400))
    }

    @Test fun chromeRowRules() {
        // short landscape wide enough for the menu groups beside the tabs: one row (914x411dp phone landscape)
        assertEquals(1, Squeeze.chromeRows(true, true, 914))
        // a portrait split-screen window is short and wider than tall, but 411dp cannot hold both: two rows
        assertEquals(2, Squeeze.chromeRows(true, true, 411))
        // the exact 600dp breakpoint, and a tablet in portrait (not short) keeps two rows
        assertEquals(1, Squeeze.chromeRows(true, true, 600))
        assertEquals(2, Squeeze.chromeRows(false, false, 1067))
        assertEquals(2, Squeeze.chromeRows(false, true, 802))
    }
}
