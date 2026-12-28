package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * QA via main, item 4/4 — `Edit: Unwrap a JSON Array into Lines` on a selection.
 *
 * The acceptance: a selected `["a","b"]` becomes two lines `a` and `b`; control: a selection that is NOT a JSON array is
 * refused WITH A REASON and the buffer is unchanged — not a silent no-op, which would read as a pass.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class UnwrapJsonArrayTest {
    private val noCursorAnimation = object : CursorAnimator {
        override fun markStartPos() {}
        override fun markEndPos() {}
        override fun start() {}
        override fun cancel() {}
        override fun isRunning() = false
        override fun animatedX() = 0f
        override fun animatedY() = 0f
        override fun animatedLineHeight() = 0f
        override fun animatedLineBottom() = 0f
    }

    private fun editor(text: String): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.primaryPane = true
        ed.setCursorAnimator(noCursorAnimation)
        ed.getComponent(EditorAutoCompletion::class.java).setEnabled(false)
        ed.setTextSize(14f)
        ed.setText(text)
        act.setContentView(ed, ViewGroup.LayoutParams(800, 600))
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 800, 600)
        return ed
    }

    /** A selection by offsets, computed from the string so an end that sits at EOF is allowed. */
    private fun select(ed: KpEditor, from: Int, to: Int) {
        val text = ed.text.toString()
        fun pos(off: Int): Pair<Int, Int> {
            val line = text.substring(0, off).count { it == '\n' }
            val ls = text.lastIndexOf('\n', off - 1) + 1
            return line to (off - ls)
        }
        val (l1, c1) = pos(from)
        val (l2, c2) = pos(to)
        ed.setSelectionRegion(l1, c1, l2, c2)
    }

    @Test fun aSelectedArrayOfTwoBecomesTwoLines() {
        val ed = editor("x = [\"a\",\"b\"]")
        select(ed, 4, 13)
        assertNull("it succeeded, so there is no reason", EditOps.unwrapJsonArray(ed))
        assertEquals("x = a\nb", ed.text.toString())
        assertEquals("two lines, not one", 1, ed.text.toString().count { it == '\n' })
        ed.undo()
        assertEquals("one undo puts the array back", "x = [\"a\",\"b\"]", ed.text.toString())
    }

    @Test fun aSelectionThatIsNotAnArrayIsRefusedWithAReasonAndTheBufferIsUnchanged() {
        for ((text, from, to, expected) in listOf(
            Quad("x = {\"a\": 1}", 4, 12, "that is an object, not an array"),
            Quad("x = \"a\"", 4, 7, "that is not a JSON array"),
            Quad("x = [1, 2]", 4, 10, "element 1 is not a string"),
            Quad("x = [\"a\",", 4, 9, "that is not valid JSON"),
            Quad("x = []", 4, 6, "the array is empty"),
        )) {
            val ed = editor(text)
            select(ed, from, to)
            val reason = EditOps.unwrapJsonArray(ed)
            assertNotNull("a refusal must SAY WHY, or it reads as a pass: $text", reason)
            assertEquals("the reason is the specific one", expected, reason)
            assertEquals("and the buffer is untouched: $text", text, ed.text.toString())
        }
    }

    @Test fun nothingSelectedIsRefusedWithAReasonToo() {
        val ed = editor("[\"a\"]")
        select(ed, 0, 0)
        assertEquals("select the JSON array first", EditOps.unwrapJsonArray(ed))
        assertEquals("[\"a\"]", ed.text.toString())
    }

    @Test fun thePaletteRowSaysTheReason() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Unwrap a JSON Array into Lines\", \"\") { jsonArrayToLines() }"))
        val helper = Regex("private fun jsonArrayToLines\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val reason = EditOps.unwrapJsonArray(ed)"))
        assertTrue("the refusal is said out loud, with the reason", helper.contains("if (reason != null) { say(\"edit.jsonArrayToLines\", \"Cannot unwrap: \" + reason); return }"))
    }

    private data class Quad(val a: String, val b: Int, val c: Int, val d: String)
}
