package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * EditOps.duplicate in the same editor harness RtlScreenshotTest builds, with one
 * variable per row:
 *
 *   1. plain ASCII          - is the crash about the text at all?
 *   2. the Arabic sample    - the exact input of the known red
 *   3. ASCII, no folding    - is the crash in the fold layout or in the edit?
 *
 * Red-first: all three are expected to fail on 5b2e2d8, at the EditOps.duplicate
 * call rather than at an assertion. No screenshot and no @GraphicsMode override:
 * app/build.gradle.kts already sets robolectric.graphicsMode=NATIVE for every unit
 * test, so annotating it here would change nothing.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class EditOpsDuplicateTest {
    private val arabicSample = listOf(
        "# \u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645",
        "name = \"\u0645\u062d\u0645\u062f \u0639\u0634\u0631\u064a\"  # user",
        "\u0647\u0630\u0627 \u0646\u0635 \u0639\u0631\u0628\u064a \u0637\u0648\u064a\u0644 \u062c\u062f\u0627 \u064a\u062c\u0628 \u0623\u0646 \u064a\u0644\u062a\u0641 \u0639\u0644\u0649 \u0623\u0643\u062b\u0631 \u0645\u0646 \u0633\u0637\u0631 \u0648\u0627\u062d\u062f \u0641\u064a \u0627\u0644\u0645\u062d\u0631\u0631 \u0647\u0630\u0627 \u0646\u0635 \u0639\u0631\u0628\u064a \u0637\u0648\u064a\u0644 \u062c\u062f\u0627 \u064a\u062c\u0628 \u0623\u0646 \u064a\u0644\u062a\u0641 \u0639\u0644\u0649 \u0623\u0643\u062b\u0631 \u0645\u0646 \u0633\u0637\u0631",
        "mixed: abc \u0623\u0628\u062c def 123 \u0661\u0662\u0663 end",
        "print(\"\u0645\u0631\u062d\u0628\u0627\")",
        "",
        "    # TODO \u0627\u0643\u062a\u0628 \u0647\u0646\u0627",
    ).joinToString("\n")

    private fun editor(text: String, folding: Boolean, w: Int = 822, h: Int = 1600): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        if (folding) FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText(text)
        act.setContentView(ed, ViewGroup.LayoutParams(w, h))
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, w, h)
        return ed
    }

    @Test fun duplicateCopiesCaretLinePlainAscii() {
        val ed = editor("a\nb\nc", folding = true)
        assertEquals(3, ed.text.lineCount)
        ed.setSelection(0, 0)
        EditOps.duplicate(ed)
        assertEquals(4, ed.text.lineCount)
        assertEquals("a", ed.text.getLineString(0))
        assertEquals("a", ed.text.getLineString(1))
    }

    @Test fun duplicateCopiesCaretLineArabic() {
        val ed = editor(arabicSample, folding = true)
        assertEquals(7, ed.text.lineCount)
        ed.setSelection(0, 0)
        EditOps.duplicate(ed)
        assertEquals(8, ed.text.lineCount)
        assertEquals(ed.text.getLineString(0), ed.text.getLineString(1))
    }

    @Test fun duplicateCopiesCaretLineWithoutFolding() {
        val ed = editor("a\nb\nc", folding = false)
        assertEquals(3, ed.text.lineCount)
        ed.setSelection(0, 0)
        EditOps.duplicate(ed)
        assertEquals(4, ed.text.lineCount)
        assertEquals("a", ed.text.getLineString(1))
    }
}
