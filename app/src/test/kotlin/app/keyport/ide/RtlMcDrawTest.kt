package app.keyport.ide

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import io.github.rosemoe.sora.widget.schemes.EditorColorScheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** RT-MC: an extra caret's selection highlight spans the same glyphs as the primary's on an RTL line. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class RtlMcDrawTest {
    private class RecCanvas(bmp: Bitmap) : Canvas(bmp) {
        val rects = ArrayList<Pair<RectF, Int>>()
        override fun drawRect(l: Float, t: Float, r: Float, b: Float, p: Paint) { rects.add(RectF(l, t, r, b) to p.color) }
        override fun drawRect(r: RectF, p: Paint) { rects.add(RectF(r) to p.color) }   // Sora draws the primary selection through this overload
        override fun drawRoundRect(r: RectF, rx: Float, ry: Float, p: Paint) { rects.add(RectF(r) to p.color) }   // round text background is on by default
    }

    @Test
    fun extraSelectionSpansSameWidthAsPrimaryOnRtl() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val line = "abc مرحبا"
        val ed = KpEditor(act); ed.setText("$line\n$line"); ed.setTextSize(14f)
        act.setContentView(ed, android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, 900))
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 900)
        // Select the Arabic word on line 0, then Ctrl+D: the extra caret holds it on line 0,
        // the primary selects the same word on line 1.
        ed.setSelectionRegion(0, 4, 0, 9)
        ed.addNextOccurrence()
        val c = RecCanvas(Bitmap.createBitmap(1080, 900, Bitmap.Config.ARGB_8888))
        ed.draw(c)
        val selColor = ed.colorScheme.getColor(EditorColorScheme.SELECTED_TEXT_BACKGROUND)
        val prim = c.rects.filter { it.second == selColor && it.first.width() > 4f }
        val extra = c.rects.filter { it.second == 0x553574F0 }
        assertTrue("primary selection highlight missing: $prim", prim.isNotEmpty())
        assertTrue("extra selection highlight missing: $extra", extra.isNotEmpty())
        val pw = prim.maxOf { it.first.width() }
        val ew = extra.fold(0f) { a, r -> a + r.first.width() }
        assertTrue("extra selection width $ew should match primary width $pw (per-char offsets collapse RTL clusters)", ew >= pw * 0.8f)
    }

    @Test
    fun extraSelectionFollowsScroll() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText((1..200).joinToString("\n") { "line $it" }); ed.setTextSize(14f)
        act.setContentView(ed, android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, 900))
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 900)
        // Select "line" on line 10, then Ctrl+D: the extra caret holds it on line 10, primary moves to line 11.
        ed.setSelectionRegion(10, 0, 10, 4)
        ed.addNextOccurrence()
        val draw = {
            val c = RecCanvas(Bitmap.createBitmap(1080, 900, Bitmap.Config.ARGB_8888))
            ed.draw(c)
            c.rects.filter { it.second == 0x553574F0 }
        }
        val before = draw()
        assertTrue("extra selection visible before scroll: $before", before.isNotEmpty())
        val dy = ed.rowHeight * 5
        ed.scroller.startScroll(0, 0, 0, dy)
        ed.scroller.abortAnimation()
        val after = draw()
        assertTrue("extra selection visible after scroll: $after", after.isNotEmpty())
        assertEquals("highlight moves up by exactly the scroll", before.minOf { it.first.top } - dy, after.minOf { it.first.top }, 1.5f)
    }
}
