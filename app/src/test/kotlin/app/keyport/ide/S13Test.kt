package app.keyport.ide

import android.app.Activity
import android.os.SystemClock
import android.view.MotionEvent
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
class S13Test {
    private fun editor(): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.foldableProvider = { FoldRanges.byIndent(ed.text.toString().lines()) }
        ed.setText("def f():\n    a = 1\n    b = 2\n\ndef g():\n    c = 3\n    d = 4\n")
        act.setContentView(ed)
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 900)
        return ed
    }

    private fun tapGutter(ed: KpEditor, line: Int, fx: Float = 0.3f) {
        val x = ed.measureTextRegionOffset() * fx
        val fl = ed.layout as FoldingLayout
        val y = (fl.rowOfLine(line) + 0.5f) * ed.rowHeight - ed.offsetY
        val t = SystemClock.uptimeMillis()
        ed.dispatchTouchEvent(MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x, y, 0))
        ed.dispatchTouchEvent(MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, x, y, 0))
    }

    @Test fun secondTapOnTheFoldArrowUnfolds() {
        val ed = editor(); val fl = ed.layout as FoldingLayout
        assertFalse(fl.isFoldedStart(0))
        tapGutter(ed, 0); assertTrue("first tap folds", fl.isFoldedStart(0))
        tapGutter(ed, 0); assertFalse("second tap unfolds", fl.isFoldedStart(0))
        tapGutter(ed, 0); assertTrue("third tap folds again", fl.isFoldedStart(0))
        // with the caret inside the fold the caret is moved to the fold line, and the next tap still unfolds
        ed.setSelection(5, 2); tapGutter(ed, 4); assertTrue(fl.isFoldedStart(4)); tapGutter(ed, 4); assertFalse(fl.isFoldedStart(4))
    }

    @Test fun everyGutterPositionTogglesBothWays() {
        val ed = editor(); val fl = ed.layout as FoldingLayout
        for (fx in listOf(0.02f, 0.1f, 0.2f, 0.3f, 0.5f, 0.7f, 0.9f, 0.98f)) {
            tapGutter(ed, 0, fx); assertTrue("fold at $fx", fl.isFoldedStart(0))
            tapGutter(ed, 0, fx); assertFalse("unfold at $fx", fl.isFoldedStart(0))
        }
    }

    @Test fun tapOnTheFoldChipUnfolds() {
        val ed = editor(); val fl = ed.layout as FoldingLayout
        fl.fold(0, 2); ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY)); ed.layout(0, 0, 1080, 900)
        ed.draw(android.graphics.Canvas(android.graphics.Bitmap.createBitmap(1080, 900, android.graphics.Bitmap.Config.ARGB_8888)))
        val rect = ed.javaClass.getDeclaredField("chipRects").also { it.isAccessible = true }.get(ed) as List<*>
        assertTrue("a chip is drawn for the folded line", rect.isNotEmpty())
        val r = (rect[0] as Pair<*, *>).first as android.graphics.RectF
        val t = SystemClock.uptimeMillis()
        ed.dispatchTouchEvent(MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, r.centerX(), r.centerY(), 0))
        ed.dispatchTouchEvent(MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, r.centerX(), r.centerY(), 0))
        assertFalse(fl.isFoldedStart(0))
    }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S13CaretTest {
    @Test fun caretLineStaysVisibleWhenTheEditorShrinks() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText((0..80).joinToString("\n") { "line $it" })
        act.setContentView(ed)
        fun lay(h: Int) {
            ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1600, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(h, android.view.View.MeasureSpec.EXACTLY))
            ed.layout(0, 0, 1600, h)
        }
        lay(900); ed.requestFocus(); ed.setSelection(8, 0)
        lay(300)
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
        val rh = ed.rowHeight
        val top = 8 * rh - ed.offsetY; val bottom = top + rh
        assertTrue("caret row inside the viewport: top=$top bottom=$bottom h=${ed.height}", top >= 0 && bottom <= ed.height)
    }
}
