package app.keyport.ide

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.ViewGroup
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The git gutter marks are drawn at the left edge: green added, blue changed, red deleted. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class GutterMarksTest {
    private fun render(marks: List<GitHunk>): Pair<Bitmap, KpEditor> {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText((1..12).joinToString("\n") { "line $it" })
        act.setContentView(ed, ViewGroup.LayoutParams(822, 1200))
        ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1200, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 822, 1200)
        ed.gitMarks = marks
        val bmp = Bitmap.createBitmap(822, 1200, Bitmap.Config.ARGB_8888)
        ed.draw(Canvas(bmp))
        return bmp to ed
    }

    private fun px(bmp: Bitmap, x: Int, y: Int) = bmp.getPixel(x, y)
    private fun isGreen(c: Int) = ((c shr 8) and 0xFF) > 0xA0 && ((c shr 16) and 0xFF) < 0x80
    private fun isBlue(c: Int) = (c and 0xFF) > 0xC0 && ((c shr 16) and 0xFF) < 0x80
    private fun isRed(c: Int) = ((c shr 16) and 0xFF) > 0xC0 && ((c shr 8) and 0xFF) < 0x80

    @Test fun addedChangedAndDeletedMarksAreDrawn() {
        val (bmp, ed) = render(listOf(GitHunk(2, 1, 0), GitHunk(5, 2, 2), GitHunk(9, 0, 1)))
        val rh = ed.rowHeight
        // Bars sit in the divider slot (k=0.72), clear of the line-number digits on the left.
        val gx = (ed.measureTextRegionOffset() - ed.dividerMarginRight - ed.dividerWidth - ed.dividerMarginLeft + ed.dividerMarginLeft * 0.72f).toInt() + 1
        assertTrue("added line 2 is green", isGreen(px(bmp, gx, rh * 1 + rh / 2)))
        assertTrue("changed line 5 is blue", isBlue(px(bmp, gx, rh * 4 + rh / 2)))
        assertTrue("changed line 6 is blue", isBlue(px(bmp, gx, rh * 5 + rh / 2)))
        assertTrue("deletion before line 9 is red", isRed(px(bmp, gx, rh * 8)))
        assertFalse("untouched line 3 has no mark", isGreen(px(bmp, gx, rh * 2 + rh / 2)) || isBlue(px(bmp, gx, rh * 2 + rh / 2)))
        assertFalse("nothing at the old left-edge position", isGreen(px(bmp, 1, rh * 1 + rh / 2)) || isBlue(px(bmp, 1, rh * 4 + rh / 2)) || isRed(px(bmp, 1, rh * 8)))
    }

    @Test fun noMarksDrawsNothing() {
        val (bmp, ed) = render(emptyList())
        val c = px(bmp, 2, ed.rowHeight + ed.rowHeight / 2)
        assertFalse(isGreen(c) || isBlue(c) || isRed(c))
    }
}
