package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * GO: NEXT / PREVIOUS BLANK LINE - jump to the start of the next empty or whitespace-only line in either direction.
 *
 * The pure helper pins that the current line is never a candidate, that spaces/tabs/CRLF count as blank, and that the
 * document edges answer null. The editor half pins the caret landing at column 0 with selection collapsed, and the
 * palette rows/ids plus the "No blank line above/below" messages.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class BlankLineNavTest {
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

    @Test fun nextAndPreviousFindTheBlankLinesAroundTheCaretLine() {
        val text = "a\n\nb\n  \nc"
        assertEquals(2, LineNav.blankLine(text, 0, true))    // line 1, empty
        assertNull(LineNav.blankLine(text, 0, false))        // nothing blank above line 0
        assertEquals(5, LineNav.blankLine(text, 3, true))    // line 3, two spaces
        assertEquals(5, LineNav.blankLine(text, 8, false))   // from "c" upward
        assertEquals(2, LineNav.blankLine(text, 5, false))   // from the spaces upward
    }

    @Test fun theCurrentLineIsNeverItsOwnAnswer() {
        val text = "a\n\nb\n  \nc"
        assertEquals(5, LineNav.blankLine(text, 2, true))    // starting on blank line 1 moves onward
        assertEquals(2, LineNav.blankLine(text, 5, false))    // starting on blank line 3 moves back
        assertNull(LineNav.blankLine(text, 2, false))         // nothing blank above line 1
        assertNull(LineNav.blankLine(text, 0, false))
    }

    @Test fun crlfAndATrailingNewlineAreHandled() {
        assertEquals(3, LineNav.blankLine("a\r\n\r\nb", 0, true))
        // The empty last line a trailing newline leaves is a line the caret can land on.
        assertEquals(2, LineNav.blankLine("a\n", 0, true))
        assertNull(LineNav.blankLine("a\nb", 0, true))
    }

    @Test fun theEditorMovesTheCaretToColumnZeroAndCollapsesTheSelection() {
        val ed = editor("a\n\nb\n\nc")
        ed.setSelectionRegion(0, 0, 0, 1)
        assertTrue(ed.gotoBlankLine(true))
        assertEquals(1, ed.cursor.leftLine)
        assertEquals(0, ed.cursor.leftColumn)
        assertFalse(ed.cursor.isSelected)
        assertTrue(ed.gotoBlankLine(true))
        assertEquals(3, ed.cursor.leftLine)
        assertTrue(ed.gotoBlankLine(false))
        assertEquals(1, ed.cursor.leftLine)
    }

    @Test fun noBlankLineLeavesTheCaretAloneAndReturnsFalse() {
        val ed = editor("a\nb\nc")
        ed.setSelection(1, 1)
        assertFalse(ed.gotoBlankLine(true))
        assertFalse(ed.gotoBlankLine(false))
        assertEquals(1, ed.cursor.leftLine)
        assertEquals(1, ed.cursor.leftColumn)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Next Blank Line\", \"\") { gotoBlankLine(true) }"))
        assertTrue(act.contains("Cmd(\"Go: Previous Blank Line\", \"\") { gotoBlankLine(false) }"))
        assertTrue(act.contains("\"go.nextBlankLine\" to { gotoBlankLine(true) }"))
        assertTrue(act.contains("\"go.prevBlankLine\" to { gotoBlankLine(false) }"))
        assertTrue(act.contains("say(\"go.blankLine\", if (down) \"No blank line below\" else \"No blank line above\")"))
    }
}
