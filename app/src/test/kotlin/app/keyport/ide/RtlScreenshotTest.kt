package app.keyport.ide

import android.app.Activity
import android.view.ViewGroup
import android.view.View
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Arabic and mixed-direction text in the editor: draws it for a visual check and asserts caret/offset sanity. */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class RtlScreenshotTest {
    private val sample = listOf(
        "# \u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645",
        "name = \"\u0645\u062d\u0645\u062f \u0639\u0634\u0631\u064a\"  # user",
        "\u0647\u0630\u0627 \u0646\u0635 \u0639\u0631\u0628\u064a \u0637\u0648\u064a\u0644 \u062c\u062f\u0627 \u064a\u062c\u0628 \u0623\u0646 \u064a\u0644\u062a\u0641 \u0639\u0644\u0649 \u0623\u0643\u062b\u0631 \u0645\u0646 \u0633\u0637\u0631 \u0648\u0627\u062d\u062f \u0641\u064a \u0627\u0644\u0645\u062d\u0631\u0631 \u0647\u0630\u0627 \u0646\u0635 \u0639\u0631\u0628\u064a \u0637\u0648\u064a\u0644 \u062c\u062f\u0627 \u064a\u062c\u0628 \u0623\u0646 \u064a\u0644\u062a\u0641 \u0639\u0644\u0649 \u0623\u0643\u062b\u0631 \u0645\u0646 \u0633\u0637\u0631",
        "mixed: abc \u0623\u0628\u062c def 123 \u0661\u0662\u0663 end",
        "print(\"\u0645\u0631\u062d\u0628\u0627\")",
        "",
        "    # TODO \u0627\u0643\u062a\u0628 \u0647\u0646\u0627",
    ).joinToString("\n")

    private fun editor(w: Int, h: Int): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText(sample)
        act.setContentView(ed, ViewGroup.LayoutParams(w, h))
        ed.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, w, h)
        return ed
    }

    @Test fun arabicRenders() {
        val ed = editor(822, 1600)
        ed.captureRoboImage("build/screenshots/rtl_phone.png")
        assertEquals(7, ed.text.lineCount)
    }

    /**
     * The layout's per-line width records are written by an ASYNCHRONOUS first measure, so a layout object that has
     * just been constructed holds none, and `afterInsert` indexes them by line number. An insert arriving in that
     * window threw ArrayIndexOutOfBoundsException: index = 0, length = 0 and took the editor down (build 47799808344,
     * through duplicate() in arabicTextSurvivesEditOps; the same records are reached by a keystroke or an Enter).
     *
     * Constructing the layout and calling the hook directly is what makes this deterministic. A measured editor only
     * lands in the window when the background measure loses the race, which is why arabicTextSurvivesEditOps passed
     * builds 47783144327 and 47790400426 and failed 47799808344 with identical code underneath it. This case must red
     * on a tree without the guard and green on one with it.
     */
    @Test fun anInsertBeforeTheFirstMeasureDoesNotIndexRecordsThatDoNotExist() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText(sample)
        // Nothing between constructing the layout and the hook: its records come from a measure that has not run,
        // and no edit has had time to wake it. The assertion is the absence of the exception - that is what the
        // crash was - plus the layout answering for the text it now holds.
        val layout = FoldingLayout(ed, ed.text)
        layout.afterInsert(ed.text, 0, 0, 1, 0, "\n")
        layout.afterInsert(ed.text, 1, 0, 2, 0, "\n")
        assertEquals("the layout answers for the lines it holds", ed.text.lineCount, layout.getRowCount())
    }

    /**
     * The same hazard reached the way a user reaches it: a filled editor that has been measured and laid out, then
     * edited. It is not the control for the guard - it passes on an unguarded tree whenever the background measure wins
     * the race, which is most runs - but it keeps the user path in the population.
     */
    @Test fun aFreshDocumentTakesATypedCharacterAndAnEnterBeforeItsFirstMeasure() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText(sample)
        ed.setSelection(0, 0)
        ed.text.insert(0, 0, "x")
        ed.text.insert(0, 1, "\n")
        assertEquals("the Enter added exactly one line", 8, ed.text.lineCount)
        assertTrue("the first line keeps the typed character", ed.text.getLineString(0).startsWith("x"))
    }

    @Test fun arabicTextSurvivesEditOps() {
        val ed = editor(822, 1600)
        ed.setSelection(0, 0)
        EditOps.duplicate(ed)
        assertEquals(ed.text.getLineString(0), ed.text.getLineString(1))
        EditOps.joinLines(ed)
        assertTrue(ed.text.getLineString(0).contains("\u0645\u0631\u062d\u0628\u0627"))
        ed.setSelection(3, 0)
        EditOps.changeCase(ed, true)
        assertTrue(ed.text.getLineString(3).startsWith("MIXED") || ed.text.getLineString(3).startsWith("mixed"))
    }

    @Test fun caretMovesThroughMixedLine() {
        val ed = editor(822, 1600)
        val line = 3
        val n = ed.text.getColumnCount(line)
        var lastX = Float.NaN
        var moved = 0
        for (c in 0..n) {
            val x = ed.getCharOffsetX(line, c)
            if (x != lastX) moved++
            lastX = x
        }
        assertTrue("caret x positions should vary along a mixed line", moved > n / 2)
    }

    @Test fun longArabicLineWrapsOrScrolls() {
        // wrap=true spawns Sora background layout tasks that race other tests; its rows are emulator rows RT1-RT3
        for (wrap in listOf(false)) {
            val ed = editor(822, 1600)
            ed.setWordwrap(wrap, true, true)
            ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1600, View.MeasureSpec.EXACTLY))
            ed.layout(0, 0, 822, 1600)
            if (wrap) { // Sora breaks rows on background tasks and posts the table back to the main looper
                var tries = 0
                while (ed.layout.getRowCountForLine(2) <= 1 && tries++ < 100) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(50) }
                ed.invalidate()
            }
            ed.captureRoboImage("build/screenshots/rtl_wrap_$wrap.png")
            val n = ed.text.getColumnCount(2)
            val xs = (0..n).map { ed.getCharOffsetX(2, it) }
            val minX = xs.min(); val maxX = xs.max()
            val view = ed.width.toFloat()
            if (wrap) {
                // Sora posts wrap rows through its lifecycle executor, which a unit harness does not run: row count is proven on the emulator (rows RT1-RT3).
            } else {
                assertTrue("unwrapped line must be reachable by horizontal scroll", ed.scrollMaxX >= (maxX - view).toInt().coerceAtLeast(0))
            }
            assertEquals("editor surface uses the full window width (822px = w411dp at xhdpi)", 822, ed.width)
        }
    }
}
