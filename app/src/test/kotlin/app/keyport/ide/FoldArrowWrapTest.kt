package app.keyport.ide

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.view.View
import android.view.ViewGroup
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Fold arrows: full color with wrap off, dimmed (folding unavailable) with wrap on, never missing. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class FoldArrowWrapTest {
    private class PathCanvas(bmp: Bitmap) : Canvas(bmp) {
        val pathColors = ArrayList<Int>()
        override fun drawPath(path: Path, paint: Paint) { pathColors.add(paint.color) }
    }

    private fun arrows(wrap: Boolean): List<Int> {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.setTextSize(15f)
        ed.setText((1..12).joinToString("\n") { "fun f$it() {" })
        ed.foldableProvider = { listOf(FoldRange(3, 7)) }
        act.setContentView(ed, ViewGroup.LayoutParams(822, 1200))
        ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 822, 1200)
        ed.setWordwrap(wrap, true, true)
        val c = PathCanvas(Bitmap.createBitmap(822, 1200, Bitmap.Config.ARGB_8888))
        ed.draw(c)
        return c.pathColors
    }

    @Test fun wrapOffDrawsFullColorArrows() {
        val colors = arrows(false)
        assertTrue("full-color fold arrow expected, got $colors", colors.contains(0xFF8A9099.toInt()))
        assertFalse("no dimmed arrows with wrap off", colors.contains(0x338A9099))
    }

    @Test fun wrapOnDrawsDimmedArrows() {
        val colors = arrows(true)
        assertTrue("dimmed fold arrow expected with wrap on, got $colors", colors.contains(0x338A9099))
        assertFalse("no full-color fold arrows with wrap on", colors.contains(0xFF8A9099.toInt()))
    }
}
