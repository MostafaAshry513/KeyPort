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
 * REMOVE DUPLICATE LINES - the first occurrence stays in place and order, later copies go, in the selected lines or the
 * whole file (the Sort Lines scope rule). These pin what counts as a duplicate: the exact text, so case and indentation
 * are not collapsed; blank lines are lines; the final newline's empty line is not one; the whole edit is one undo.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class RemoveDuplicateLinesTest {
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

    @Test fun theFirstOccurrenceKeepsItsPlaceAndOrder() {
        assertEquals(listOf("b", "a", "c"), EditOps.dedupeBlock(listOf("b", "a", "b", "c", "a")))
        assertEquals(emptyList<String>(), EditOps.dedupeBlock(emptyList()))
    }

    @Test fun caseAndIndentationArePartOfTheLine() {
        // A and a, and a line with and without leading space, are different lines and both stay.
        assertEquals(listOf("a", "A", " a"), EditOps.dedupeBlock(listOf("a", "A", " a", "a")))
    }

    @Test fun wholeDocumentDedupesWithNoSelectionAndKeepsTheTrailingNewline() {
        val ed = editor("a\nb\na\n")
        ed.setSelection(0, 0)
        val n = EditOps.removeDuplicateLines(ed)
        assertEquals(1, n)
        assertEquals("a\nb\n", ed.text.toString())
        // A second run on what is now unique changes nothing.
        assertEquals(0, EditOps.removeDuplicateLines(ed))
        assertEquals("a\nb\n", ed.text.toString())
    }

    @Test fun aSelectionIsTheOnlyScope() {
        val ed = editor("a\na\nb\nb\n")
        ed.setSelectionRegion(0, 0, 1, 1)
        val n = EditOps.removeDuplicateLines(ed)
        assertEquals(1, n)
        assertEquals("the second block was not in the selection", "a\nb\nb\n", ed.text.toString())
    }

    @Test fun duplicateBlankLinesCollapseToOne() {
        val ed = editor("a\n\n\nb\n")
        ed.setSelection(0, 0)
        assertEquals(1, EditOps.removeDuplicateLines(ed))
        assertEquals("a\n\nb\n", ed.text.toString())
    }

    @Test fun noDuplicatesLeavesTheDocumentAlone() {
        val ed = editor("a\nb\nc\n")
        ed.setSelection(0, 0)
        assertEquals(0, EditOps.removeDuplicateLines(ed))
        assertEquals("a\nb\nc\n", ed.text.toString())
    }

    @Test fun oneUndoRestoresEveryRemovedLine() {
        val ed = editor("a\nb\na\nc\nb\n")
        ed.setSelection(0, 0)
        assertEquals(2, EditOps.removeDuplicateLines(ed))
        assertEquals("a\nb\nc\n", ed.text.toString())
        ed.undo()
        assertEquals("a\nb\na\nc\nb\n", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove Duplicate Lines\", \"\") { editOp { val n = EditOps.removeDuplicateLines(it); toast(if (n == 0) \"No duplicate lines\" else \"Removed \$n duplicate line(s)\") } }"))
        assertTrue(act.contains("\"edit.removeDuplicateLines\" to { editOp { val n = EditOps.removeDuplicateLines(it);"))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(
            "the dedupe is one batch edit through one replace",
            Regex("fun removeDuplicateLines\\(ed: CodeEditor\\): Int \\{[\\s\\S]{0,700}?beginBatchEdit\\(\\)[\\s\\S]{0,300}?t\\.replace\\(a, 0, b, ed\\.len\\(b\\), kept\\.joinToString\\(\"\\\\n\"\\)\\)[\\s\\S]{0,200}?endBatchEdit\\(\\)").containsMatchIn(ops),
        )
    }
}
