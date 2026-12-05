package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * kp-arabic-rtl: the scope of this branch, one test per claim the editor makes about Arabic text.
 *
 * 1. [arabicLettersRunRightToLeft] - inside an Arabic run the caret moves left as the column grows, at every text size,
 *    so the run is laid out right to left and not left to right letter by letter.
 * 2. [mixedLineKeepsLatinCodeInPlace] - on a line of code with an Arabic string and an Arabic comment, the Latin code
 *    keeps its left-to-right order and stays left of the Arabic text: the Arabic run does not drag the code with it.
 * 3. [arabicShapesAtEveryZoomLevel] - the same Arabic file drawn at the smallest and the largest font size the app
 *    offers, captured as frames so the joining of the letters can be looked at rather than inferred from offsets.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class RtlScopeTest {
    // "مرحبا بالعالم" - two words, so the space between them is part of the run
    private val arabic = "\u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645"
    // "تعليق" - a comment word
    private val comment = "\u062a\u0639\u0644\u064a\u0642"

    private fun editor(text: String, size: Float, w: Int = 822, h: Int = 1200): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(size)
        ed.setText(text)
        act.setContentView(ed, ViewGroup.LayoutParams(w, h))
        ed.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, w, h)
        return ed
    }

    private fun xs(ed: KpEditor, line: Int, from: Int, to: Int): List<Float> = (from..to).map { ed.getCharOffsetX(line, it) }

    /** An Arabic run is laid out right to left: every further column sits to the left of the one before it. */
    @Test fun arabicLettersRunRightToLeft() {
        for (size in listOf(9f, 15f, 28f)) {
            val ed = editor(arabic, size)
            val x = xs(ed, 0, 0, 4)   // five letters of the first word
            for (i in 0 until x.size - 1) {
                assertTrue("size $size: column $i at ${x[i]} should sit right of column ${i + 1} at ${x[i + 1]}", x[i] > x[i + 1])
            }
        }
    }

    /**
     * A line of code with Arabic in it: the Latin code keeps its order and stays left of the Arabic text, and the Arabic
     * runs are right to left inside themselves. If the line were laid out as one right-to-left paragraph the code would
     * move to the right end and read backwards.
     */
    @Test fun mixedLineKeepsLatinCodeInPlace() {
        val line = "val x = \"$arabic\" // $comment"
        val ed = editor(line, 15f)
        val latin = xs(ed, 0, 0, 3)   // v a l
        assertTrue("the code reads left to right: $latin", latin[0] < latin[1] && latin[1] < latin[2])
        // the Arabic string starts after the opening quote (column 9) and ends before the closing quote
        val arabicStart = line.indexOf(arabic)
        val run = xs(ed, 0, arabicStart, arabicStart + arabic.length - 1)
        assertTrue("the Arabic string is right to left: $run", run[0] > run[1])
        assertTrue("the Arabic string sits right of the code: code ends at ${latin[2]}, string starts at ${run[0]}", run[0] > latin[2])
        // the comment word at the end is its own right-to-left run, still right of the string's last letter
        val commentStart = line.lastIndexOf(comment)
        val c = xs(ed, 0, commentStart, commentStart + comment.length - 1)
        assertTrue("the comment is right to left: $c", c[0] > c[1])
        assertTrue("the comment sits right of the code", c[0] > latin[2])
    }

    /** The same file at the app's smallest and largest font size, drawn as frames: the letters must join at both. */
    @Test fun arabicShapesAtEveryZoomLevel() {
        val file = listOf(
            "# \u0645\u0644\u0641 \u0639\u0631\u0628\u064a",
            "",
            "def \u062f\u0627\u0644\u0629(\u0633):",
            "    \u0637\u0628\u0639(\"\u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645\")",
            "    return \u0633",
            "",
            "# $comment: \u0647\u0630\u0627 \u062a\u0639\u0644\u064a\u0642 \u0639\u0631\u0628\u064a \u0642\u0635\u064a\u0631",
            "name = \"\u0645\u062d\u0645\u062f\"",
        ).joinToString("\n")
        for (size in listOf(9f, 15f, 28f)) {
            val ed = editor(file, size)
            assertEquals("the file keeps its eight lines at size $size", 8, ed.text.lineCount)
            ed.captureRoboImage("build/screenshots/rtl_zoom_${size.toInt()}.png")
        }
        val mixed = editor("val s = \"$arabic\" // $comment", 15f)
        mixed.captureRoboImage("build/screenshots/rtl_mixed_line.png")
    }
}
