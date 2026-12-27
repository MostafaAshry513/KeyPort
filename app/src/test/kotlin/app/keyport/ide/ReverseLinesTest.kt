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
 * EDIT: REVERSE LINES - the selected lines reversed in place, or the whole file with no selection (the Sort Lines
 * scope rule, final newline's empty line excluded), in one undo step. A single line or a block that reads the same
 * backwards is left alone.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class ReverseLinesTest {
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

    @Test fun thePureBlockIsJustReversed() {
        assertEquals(listOf("c", "b", "a"), EditOps.reverseBlock(listOf("a", "b", "c")))
        assertEquals(emptyList<String>(), EditOps.reverseBlock(emptyList()))
    }

    @Test fun wholeDocumentReversesWithNoSelectionAndKeepsTheTrailingNewline() {
        val ed = editor("a\nb\nc\n")
        ed.setSelection(0, 0)
        EditOps.reverseLines(ed)
        assertEquals("c\nb\na\n", ed.text.toString())
    }

    @Test fun aSelectionReversesOnlyTheSelectedLines() {
        val ed = editor("a\nb\nc\nd\n")
        ed.setSelectionRegion(1, 0, 2, 1)
        EditOps.reverseLines(ed)
        assertEquals("a\nc\nb\nd\n", ed.text.toString())
    }

    @Test fun aSingleLineOrAPalindromicBlockIsNotRewritten() {
        val one = editor("only\n")
        one.setSelectionRegion(0, 0, 0, 2)
        EditOps.reverseLines(one)
        assertEquals("only\n", one.text.toString())

        val same = editor("a\na\n")
        same.setSelection(0, 0)
        EditOps.reverseLines(same)
        assertEquals("a\na\n", same.text.toString())
    }

    @Test fun oneUndoRestoresTheOriginalOrder() {
        val ed = editor("a\nb\nc\n")
        ed.setSelection(0, 0)
        EditOps.reverseLines(ed)
        assertEquals("c\nb\na\n", ed.text.toString())
        ed.undo()
        assertEquals("a\nb\nc\n", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Reverse Lines\", \"\") { editOp { EditOps.reverseLines(it) } }"))
        assertTrue(act.contains("\"edit.reverseLines\" to { editOp { EditOps.reverseLines(it) } }"))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(Regex("fun reverseLines\\(ed: CodeEditor\\) \\{[\\s\\S]{0,700}?beginBatchEdit\\(\\)[\\s\\S]{0,300}?endBatchEdit\\(\\)").containsMatchIn(ops))
    }
}
