package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * EDIT: STRIP ANSI ESCAPE CODES - clean a log pasted out of a terminal, in the selection or the whole file.
 *
 * The pure grammar pins the sequences the command claims to remove (CSI colour/cursor, OSC title, charset select, RIS,
 * two-char Fe) and that plain text, newlines and a lone ESC survive. The editor half pins selection scope, caret
 * preservation, one undo and the palette/id wiring.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class StripAnsiTest {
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

    @Test fun colourAndCursorSequencesAreRemovedAndTheTextSurvives() {
        val (out, n) = AnsiText.strip("\u001B[31mred\u001B[0m and \u001B[2J\u001B[Hclear")
        assertEquals("red and clear", out)
        assertEquals(4, n)
    }

    @Test fun oscTitlesCharsetSelectAndRisAreRemoved() {
        val (out, n) = AnsiText.strip("\u001B]0;a title\u0007hello \u001B(Bworld\u001Bc!")
        assertEquals("hello world!", out)
        assertEquals(3, n)
    }

    @Test fun textNewlinesAndALoneEscapeAreNotTouched() {
        val plain = "line one\n\tline two\n"
        val (out, n) = AnsiText.strip(plain)
        assertEquals(plain, out)
        assertEquals(0, n)
        val lone = "a\u001Bxb"
        assertEquals(lone, AnsiText.strip(lone).first)
        assertEquals(0, AnsiText.strip(lone).second)
    }

    @Test fun wholeDocumentStripKeepsTheCaretInPlaceAfterTheStrippedPrefix() {
        val ed = editor("\u001B[31mred\u001B[0m\nplain")
        ed.setSelection(1, 2)
        assertEquals(2, EditOps.stripAnsi(ed))
        assertEquals("red\nplain", ed.text.toString())
        assertEquals(1, ed.cursor.leftLine)
        assertEquals(2, ed.cursor.leftColumn)
    }

    @Test fun aSelectionIsStrippedAloneAndStaysSelected() {
        val ed = editor("a \u001B[31mred\u001B[0m b")
        ed.setSelectionRegion(0, 2, 0, 14)
        assertEquals(2, EditOps.stripAnsi(ed))
        assertEquals("a red b", ed.text.toString())
        assertTrue(ed.cursor.isSelected)
        assertEquals("red", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun noSequencesChangesNothingAndOneUndoRestoresEverything() {
        val ed = editor("plain")
        ed.setSelection(0, 0)
        assertEquals(0, EditOps.stripAnsi(ed))
        assertEquals("plain", ed.text.toString())

        val ed2 = editor("\u001B[31mred\u001B[0m")
        ed2.setSelection(0, 0)
        assertEquals(2, EditOps.stripAnsi(ed2))
        assertEquals("red", ed2.text.toString())
        ed2.undo()
        assertEquals("\u001B[31mred\u001B[0m", ed2.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Strip ANSI Escape Codes\", \"\") { editOp { val n = EditOps.stripAnsi(it); toast(if (n == 0) \"No ANSI escape codes\" else \"Removed \$n ANSI escape code(s)\") } }"))
        assertTrue(act.contains("\"edit.stripAnsi\" to { editOp { val n = EditOps.stripAnsi(it);"))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(Regex("fun stripAnsi\\(ed: CodeEditor\\): Int \\{[\\s\\S]{0,900}?beginBatchEdit\\(\\)[\\s\\S]{0,300}?endBatchEdit\\(\\)").containsMatchIn(ops))
    }
}
