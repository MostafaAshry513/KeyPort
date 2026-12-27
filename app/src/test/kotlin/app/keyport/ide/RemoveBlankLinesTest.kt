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
 * REMOVE BLANK LINES - empty and whitespace-only lines leave WITH their line breaks, in the selected lines or the whole
 * file, in one undo step. These pin the cases where deleting only the line's text would leave an empty line behind: a
 * run in the middle, a run at the end, a file that is all blank, and the trailing newline that is not itself a line.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class RemoveBlankLinesTest {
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

    @Test fun wholeDocumentDropsEmptyAndWhitespaceOnlyLinesIncludingTheirBreaks() {
        val ed = editor("a\n\n  \nb\n")
        ed.setSelection(0, 0)
        val n = EditOps.removeBlankLines(ed)
        assertEquals(2, n)
        assertEquals("a\nb\n", ed.text.toString())
    }

    @Test fun aSelectionIsTheOnlyScope() {
        val ed = editor("a\n\nb\n\nc\n")
        // Selecting to column 0 of the next line takes the newline and not the next line (EditOps.range's rule).
        ed.setSelectionRegion(1, 0, 2, 0)
        val n = EditOps.removeBlankLines(ed)
        assertEquals(1, n)
        assertEquals("a\nb\n\nc\n", ed.text.toString())
    }

    @Test fun aBlankLineAtTheEndOfTheFileAlsoTakesTheNewlineBeforeIt() {
        val ed = editor("a\nb\n  ")
        ed.setSelection(0, 0)
        assertEquals(1, EditOps.removeBlankLines(ed))
        assertEquals("no trailing empty line is left", "a\nb", ed.text.toString())
    }

    @Test fun aFileWithOnlyBlankLinesBecomesEmpty() {
        val ed = editor("\n\n")
        ed.setSelection(0, 0)
        assertEquals(2, EditOps.removeBlankLines(ed))
        assertEquals("", ed.text.toString())
    }

    @Test fun noBlankLinesChangesNothing() {
        val ed = editor("a\nb\nc\n")
        ed.setSelection(0, 0)
        assertEquals(0, EditOps.removeBlankLines(ed))
        assertEquals("a\nb\nc\n", ed.text.toString())
    }

    @Test fun oneUndoRestoresEveryRemovedBlankLine() {
        val ed = editor("a\n\n\nb\n  \nc\n")
        ed.setSelection(0, 0)
        assertEquals(3, EditOps.removeBlankLines(ed))
        assertEquals("a\nb\nc\n", ed.text.toString())
        ed.undo()
        assertEquals("a\n\n\nb\n  \nc\n", ed.text.toString())
    }

    @Test fun blankRunsSeparatedByContentAreAllRemoved() {
        val ed = editor("\n a\n\nb\n\n")
        ed.setSelection(0, 0)
        // Leading blank, the middle blank, and the blank line before the final newline; the final newline itself stays.
        assertEquals(3, EditOps.removeBlankLines(ed))
        assertEquals(" a\nb\n", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove Blank Lines\", \"\") { editOp { val n = EditOps.removeBlankLines(it); toast(if (n == 0) \"No blank lines\" else \"Removed \$n blank line(s)\") } }"))
        assertTrue(act.contains("\"edit.removeBlankLines\" to { editOp { val n = EditOps.removeBlankLines(it);"))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(
            "the blank removal is one batch edit",
            Regex("fun removeBlankLines\\(ed: CodeEditor\\): Int \\{[\\s\\S]{0,1600}?beginBatchEdit\\(\\)[\\s\\S]{0,800}?endBatchEdit\\(\\)").containsMatchIn(ops),
        )
    }
}
