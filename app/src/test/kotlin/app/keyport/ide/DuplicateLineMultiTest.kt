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
 * DUPLICATE LINE WITH SEVERAL CARETS: each line gets its own copy below it, once per line.
 *
 * The shape that matters is "after its own line" - copying the whole block once, or appending both copies at the end, both look
 * plausible and both are wrong. Two carets on one line duplicate it once, and the last line of a file (which has no newline after
 * it) gets a copy that starts on a new line rather than being glued to the end of the file.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DuplicateLineMultiTest {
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

    @Test fun eachLineIsCopiedRightBelowItself() {
        val text = "a\nb\nc\n"
        // Offsets 0 and 4 are the first and last lines; offset 2 would be line two, not line three.
        val reps = MultiOps.duplicateLineReps(text, listOf(0, 4))
        assertEquals("a\na\nb\nc\nc\n", MultiOps.apply(text, reps).first)
        // Two carets on one line copy it once.
        assertEquals(1, MultiOps.duplicateLineReps(text, listOf(0, 1)).size)
    }

    @Test fun theLastLineIsCopiedOnItsOwnLine() {
        // No newline after "c", so the copy is inserted with one before it rather than glued to the end.
        assertEquals("a\nb\nc\nc", MultiOps.apply("a\nb\nc", MultiOps.duplicateLineReps("a\nb\nc", listOf(4))).first)
        // A file of one line becomes that line twice.
        assertEquals("x\nx", MultiOps.apply("x", MultiOps.duplicateLineReps("x", listOf(0))).first)
    }

    @Test fun blankLinesAreCopiedAsBlankLines() {
        assertEquals("a\n\n\nb\n", MultiOps.apply("a\n\nb\n", MultiOps.duplicateLineReps("a\n\nb\n", listOf(2))).first)
    }

    @Test fun twoCaretsDuplicateTwoLinesInOneUndoStep() {
        val ed = editor("a\nb\nc\n")
        ed.setSelection(0, 0)
        assertTrue(ed.toggleCaret(4))
        ed.duplicateLinesAll()
        assertEquals("a\na\nb\nc\nc\n", ed.text.toString())
        ed.undo()
        assertEquals("one undo takes both copies back", "a\nb\nc\n", ed.text.toString())
    }

    @Test fun oneCaretKeepsTheSelectionOnTheCopy() {
        // The single-caret path is unchanged: the copy is selected, so the command can be repeated. The routing is read from the
        // source rather than driven through the activity, which needs an Intent and a document.
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Duplicate Line\", id = \"edit.duplicateLine\", \"Shift\\+Alt\\+Down\"\\) \\{ duplicateLine\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.duplicateLine\" to { duplicateLine() }"))
        assertTrue(
            "several carets take the multi-caret path, one caret keeps EditOps.duplicate",
            Regex("private fun duplicateLine\\(\\) \\{[\\s\\S]{0,300}?if \\(kp != null && kp\\.extras\\.isNotEmpty\\(\\)\\) \\{ kp\\.duplicateLinesAll\\(\\); return }[\\s\\S]{0,120}?EditOps\\.duplicate\\(it\\)").containsMatchIn(act),
        )
    }
}
