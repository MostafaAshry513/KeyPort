package app.keyport.ide

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import android.view.ViewGroup
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Gutter overlays (fold chips, git bars) must follow the text when the editor scrolls. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class FoldGitScrollTest {
    private class RecCanvas(bmp: Bitmap) : Canvas(bmp) {
        val roundRects = ArrayList<Pair<RectF, Int>>()
        override fun drawRoundRect(left: Float, top: Float, right: Float, bottom: Float, rx: Float, ry: Float, paint: Paint) {
            roundRects.add(RectF(left, top, right, bottom).also { matrix.mapRect(it) } to paint.color)   // on-screen position, through the canvas matrix
        }
    }

    private fun build(): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText((1..200).joinToString("\n") { "fun f$it() {" })
        act.setContentView(ed, ViewGroup.LayoutParams(822, 1200))
        ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 822, 1200)
        return ed
    }

    private fun isGreen(c: Int) = ((c shr 8) and 0xFF) > 0xA0 && ((c shr 16) and 0xFF) < 0x80

    @Test
    fun foldChipFollowsScroll() {
        val ed = build()
        val fl = ed.layout as FoldingLayout
        fl.fold(20, 25)
        val draw = {
            val c = RecCanvas(Bitmap.createBitmap(822, 1200, Bitmap.Config.ARGB_8888))
            c.translate(-ed.scrollX.toFloat(), -ed.scrollY.toFloat())   // the parent translates the canvas by -scroll before onDraw
            ed.draw(c)
            c.roundRects.filter { it.second == 0xFF3574F0.toInt() }
        }
        val before = draw()
        assertTrue("fold chip visible before scroll: $before", before.isNotEmpty())
        val dy = ed.rowHeight * 5
        ed.scroller.startScroll(0, 0, 0, dy)
        ed.scroller.abortAnimation()
        val after = draw()
        assertTrue("fold chip visible after scroll: $after", after.isNotEmpty())
        assertEquals("chip moves up by exactly the scroll", before.minOf { it.first.top } - dy, after.minOf { it.first.top }, 1.5f)
    }

    @Test
    fun gitBarStraddlingTheTopEdgeIsClamped() {
        val ed = build()
        ed.gitMarks = listOf(GitHunk(21, 1, 0))
        val rh = ed.rowHeight
        val gx = (ed.measureTextRegionOffset() - ed.dividerMarginRight - ed.dividerWidth - ed.dividerMarginLeft + ed.dividerMarginLeft * 0.72f).toInt() + 1
        ed.scroller.startScroll(0, 0, 0, rh * 20 + rh / 2)   // line 21 is half above the editor's top edge
        ed.scroller.abortAnimation()
        val margin = 100
        val bmp = Bitmap.createBitmap(822, 1200 + margin, Bitmap.Config.ARGB_8888)
        Canvas(bmp).also { it.translate(0f, margin.toFloat()); it.translate(-ed.scrollX.toFloat(), -ed.scrollY.toFloat()); ed.draw(it) }
        assertTrue("the visible half of the bar is drawn", isGreen(bmp.getPixel(gx, margin + 2)))
        for (y in 0 until margin) assertFalse("no bar above the editor at y=$y", isGreen(bmp.getPixel(gx, y)))
    }

    @Test
    fun gitBarsFollowScroll() {
        val ed = build()
        ed.gitMarks = listOf(GitHunk(21, 1, 0))
        val rh = ed.rowHeight
        val gx = (ed.measureTextRegionOffset() - ed.dividerMarginRight - ed.dividerWidth - ed.dividerMarginLeft + ed.dividerMarginLeft * 0.72f).toInt() + 1
        val bmp1 = Bitmap.createBitmap(822, 1200, Bitmap.Config.ARGB_8888)
        Canvas(bmp1).also { it.translate(-ed.scrollX.toFloat(), -ed.scrollY.toFloat()); ed.draw(it) }
        assertTrue("added line 21 is green before scroll", isGreen(bmp1.getPixel(gx, rh * 20 + rh / 2)))
        ed.scroller.startScroll(0, 0, 0, rh * 5)
        ed.scroller.abortAnimation()
        val bmp2 = Bitmap.createBitmap(822, 1200, Bitmap.Config.ARGB_8888)
        Canvas(bmp2).also { it.translate(-ed.scrollX.toFloat(), -ed.scrollY.toFloat()); ed.draw(it) }
        assertTrue("bar moved up with the text after scroll", isGreen(bmp2.getPixel(gx, rh * 15 + rh / 2)))
        assertFalse("no bar left behind at the old row", isGreen(bmp2.getPixel(gx, rh * 20 + rh / 2)))
    }

    // Passes alone, but a word-wrap editor poisons Sora's shared layout executor for every later test in the JVM (ImeMcTest, RtlScreenshotTest then fail with AIOOBE/RejectedExecution). Covered by device row GIT-WRAP.
    @org.junit.Ignore("poisons the shared layout executor; device row GIT-WRAP covers it")
    @Test
    fun gitBarsDrawWithWordWrap() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.isWordwrap = true
        ed.setText("one\n" + "long ".repeat(80) + "\nthree\nfour\nfive")
        act.setContentView(ed, ViewGroup.LayoutParams(822, 1200))
        ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 822, 1200)
        assertFalse(ed.layout is FoldingLayout)
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 822, 1200)
        ed.gitMarks = listOf(GitHunk(2, 1, 0), GitHunk(5, 1, 0))
        val gx = (ed.measureTextRegionOffset() - ed.dividerMarginRight - ed.dividerWidth - ed.dividerMarginLeft + ed.dividerMarginLeft * 0.72f).toInt() + 1
        val bmp = Bitmap.createBitmap(822, 1200, Bitmap.Config.ARGB_8888)
        Canvas(bmp).also { ed.draw(it) }
        val top2 = ed.layout.getCharLayoutOffset(1, 0)[0].toInt() - ed.rowHeight
        assertTrue("first row of wrapped line 2", isGreen(bmp.getPixel(gx, top2 + ed.rowHeight / 2)))
        val bottom2 = ed.layout.getCharLayoutOffset(1, ed.text.getColumnCount(1))[0].toInt()
        assertTrue("last row of wrapped line 2 (bottom=$bottom2 top=$top2 rh=${ed.rowHeight})", isGreen(bmp.getPixel(gx, bottom2 - ed.rowHeight / 2)))
        val top5 = ed.layout.getCharLayoutOffset(4, 0)[0].toInt() - ed.rowHeight
        assertTrue("line 5", isGreen(bmp.getPixel(gx, top5 + ed.rowHeight / 2)))
        val top3 = ed.layout.getCharLayoutOffset(2, 0)[0].toInt() - ed.rowHeight
        assertFalse("line 3 unchanged", isGreen(bmp.getPixel(gx, top3 + ed.rowHeight / 2)))
    }
}
