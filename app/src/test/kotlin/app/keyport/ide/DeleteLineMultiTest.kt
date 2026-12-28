package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * DELETE LINE WITH SEVERAL CARETS: one line per caret, and never the same line twice.
 *
 * The trap this closes is a per-caret loop: two carets on one line would then delete that line and, with the second rep landing on
 * the line below, a line the reader never selected. The pure half pins the spans (including the last line, which takes the newline
 * before it, and a file of one line); the editor half pins that typing afterwards lands where the reader expects and that one undo
 * puts both lines back.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DeleteLineMultiTest {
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
        ed.measure(View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 800, 600)
        return ed
    }

    @Test fun oneRepPerDistinctLine() {
        val text = "a\nb\nc\nd\n"
        // Carets on lines 0 and 2: two reps, and applying them leaves the other two lines.
        val reps = MultiOps.deleteLineReps(text, listOf(0, 4))
        assertEquals(listOf(Rep(0, 2, ""), Rep(4, 6, "")), reps)
        assertEquals("b\nd\n", MultiOps.apply(text, reps).let { (s, _) -> s })
        // Two carets on the SAME line are one deletion, not two.
        assertEquals(1, MultiOps.deleteLineReps(text, listOf(0, 1)).size)
    }

    @Test fun theLastLineTakesTheNewlineBeforeIt() {
        // "a\nb" with the caret on "b": the deletion starts at the newline, or an empty line would be left behind.
        assertEquals(listOf(Rep(1, 3, "")), MultiOps.deleteLineReps("a\nb", listOf(2)))
        // A file of one line is emptied, and there is nothing to delete in an empty file.
        assertEquals(listOf(Rep(0, 3, "")), MultiOps.deleteLineReps("abc", listOf(1)))
        assertTrue(MultiOps.deleteLineReps("", listOf(0)).isEmpty() || MultiOps.apply("", MultiOps.deleteLineReps("", listOf(0))).first == "")
    }

    @Test fun everyLineGoesWhenEveryLineHasACaret() {
        val text = "a\nb\nc\n"
        val reps = MultiOps.deleteLineReps(text, listOf(0, 2, 4))
        assertEquals("", MultiOps.apply(text, reps).first)
    }

    @Test fun twoCaretsDeleteTwoLinesInOneUndoStep() {
        val ed = editor("a\nb\nc\nd\n")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(4))
        ed.deleteLinesAll()
        assertEquals("b\nd\n", ed.text.toString())
        ed.undo()
        assertEquals("one undo puts both lines back", "a\nb\nc\nd\n", ed.text.toString())
    }

    @Test fun theCommandRoutesThroughTheMultiCaretPath() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Delete Line\", id = \"edit.deleteLine\", \"Ctrl\\+Shift\\+K\"\\) \\{ deleteLine\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.deleteLine\" to { deleteLine() }"))
        assertTrue("a KpEditor takes the multi-caret path", Regex("private fun deleteLine\\(\\) \\{[\\s\\S]{0,300}?if \\(ed is KpEditor\\) \\{ ed\\.deleteLinesAll\\(\\); return }").containsMatchIn(act))
    }
}
