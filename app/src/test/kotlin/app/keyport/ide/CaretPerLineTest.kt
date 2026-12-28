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
 * EDIT: ADD A CURSOR ON EACH SELECTED LINE - the block a reader has selected becomes one caret per line at that line's
 * first non-blank character, so the next keystroke lands on every selected line; a single line or no selection is
 * refused and leaves the caret where it was.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class CaretPerLineTest {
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

    private fun select(ed: KpEditor, from: Int, to: Int) {
        val p = ed.text.indexer.getCharPosition(from)
        val q = ed.text.indexer.getCharPosition(to)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
    }

    // ---- the pure split ------------------------------------------------------------------------------------------

    @Test fun oneCaretPerLineAtTheFirstNonBlankCharacter() {
        assertEquals(listOf(0, 2, 4), MultiOps.caretsPerLine("a\nb\nc", 0, 5))
        assertEquals("indentation is skipped", listOf(2, 5), MultiOps.caretsPerLine("  a\n\tb", 0, 6))
        assertEquals("a blank line keeps its start", listOf(0, 2, 3), MultiOps.caretsPerLine("a\n\nb", 0, 4))
    }

    @Test fun theLineTheSelectionStopsAtIsNotCounted() {
        assertEquals("dragging down leaves the caret at the next line's start", listOf(0, 2), MultiOps.caretsPerLine("a\nb\nc", 0, 4))
        assertEquals("a selection inside one line is one caret", listOf(0), MultiOps.caretsPerLine("abc", 0, 2))
    }

    @Test fun anEmptySelectionHasNoBlockToSplit() {
        assertEquals(emptyList<Int>(), MultiOps.caretsPerLine("a\nb", 2, 2))
        assertEquals(emptyList<Int>(), MultiOps.caretsPerLine("", 0, 0))
    }

    @Test fun aBackwardsSelectionSplitsTheSameWay() {
        assertEquals(listOf(0, 2, 4), MultiOps.caretsPerLine("a\nb\nc", 5, 0))
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun theEditorPlacesACaretOnEverySelectedLineAndTypingReachesThemAll() {
        val ed = editor("one\ntwo\nthree\n")
        select(ed, 0, 13)
        assertEquals(3, ed.caretsForSelectedLines())
        assertEquals(0, ed.cursor.left)
        assertEquals("two extras", 2, ed.extras.size)
        assertEquals(listOf(4, 8), ed.extras.map { it.head })
        // The next keystroke lands on every selected line at once - the whole point of the command. type() is the
        // multi-caret path the soft keyboard's InputConnection wrapper and the hardware keys both end in.
        ed.type("#")
        assertEquals("#one\n#two\n#three\n", ed.text.toString())
    }

    @Test fun theEditorIndentedBlockPutsCaretsOnTheTextNotTheIndentation() {
        val ed = editor("    a\n    b\n")
        select(ed, 0, 12)
        assertEquals(2, ed.caretsForSelectedLines())
        assertEquals(4, ed.cursor.left)
        assertEquals(listOf(10), ed.extras.map { it.head })
    }

    @Test fun theEditorRefusesASingleLineAndLeavesTheSelectionAlone() {
        val ed = editor("only one line")
        select(ed, 0, 4)
        assertEquals(1, ed.caretsForSelectedLines())
        assertEquals("the selection is untouched", 0, ed.cursor.left)
        assertEquals(4, ed.cursor.right)
        assertEquals(0, ed.extras.size)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Add a Cursor on Each Selected Line\", \"\") { addCaretPerLine() }"))
        assertTrue(act.contains("\"edit.caretPerLine\" to { addCaretPerLine() }"))
        val helper = Regex("private fun addCaretPerLine\\(\\) \\{([\\s\\S]{0,600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ed.caretsForSelectedLines()"))
        assertTrue(helper.contains("if (n < 2) { say(\"edit.caretPerLine\", \"Select more than one line first\"); return }"))
        assertTrue(helper.contains("say(\"edit.caretPerLine\", \"\$n cursors\")"))
    }
}
