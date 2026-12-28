package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * MARKDOWN: CONVERT SELECTION TO TABLE - the CSV/TSV a reader pasted out of a spreadsheet becomes a Markdown table in
 * place: first line is the header, a separator follows, short rows are padded, `|` is escaped, quoted cells are
 * unquoted, and a block with no tab and no comma is refused instead of becoming a one-column table.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MdTableFromTextTest {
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

    // ---- the conversion ------------------------------------------------------------------------------------------

    @Test fun aCsvBlockBecomesAHeaderSeparatorAndBodyRows() {
        assertEquals(
            "| a | b |\n| --- | --- |\n| 1 | 2 |",
            MdTable.fromDelimited("a,b\n1,2"),
        )
        assertEquals("one row is still a valid table", "| a | b |\n| --- | --- |", MdTable.fromDelimited("a,b"))
    }

    @Test fun tabsWinOverCommasAndShortRowsArePadded() {
        assertEquals("| a | b, c |\n| --- | --- |\n| 1 |  |", MdTable.fromDelimited("a\tb, c\n1"))
    }

    @Test fun pipesAreEscapedAndQuotedCellsAreUnquoted() {
        assertEquals("| a\\|b | c |\n| --- | --- |", MdTable.fromDelimited("a|b,c"))
        assertEquals("| x, y | z |\n| --- | --- |", MdTable.fromDelimited("\"x, y\",z"))
        assertEquals("doubled quotes become one", "| a\"b | z |\n| --- | --- |", MdTable.fromDelimited("\"a\"\"b\",z"))
    }

    @Test fun blankLinesAndCarriageReturnsAreDropped() {
        assertEquals("| a | 1 |\n| --- | --- |\n| b | 2 |", MdTable.fromDelimited("a,1\r\n\r\nb,2\r\n"))
    }

    @Test fun aBlockWithNoDelimiterOrTooManyRowsIsRefused() {
        assertNull("prose is not a one-column table", MdTable.fromDelimited("just words here"))
        assertNull(MdTable.fromDelimited(""))
        assertNull(MdTable.fromDelimited((1..MdTable.MAX_ROWS + 1).joinToString("\n") { "a,$it" }))
        assertNull("too many columns", MdTable.fromDelimited("a,".repeat(MdTable.MAX_COLS) + "z"))
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun theEditorReplacesTheSelectionWithTheTableAndOneUndoRestoresIt() {
        val ed = editor("before\na,b\n1,2\nafter\n")
        val p = ed.text.indexer.getCharPosition(7)
        val q = ed.text.indexer.getCharPosition(14)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        val table = MdTable.fromDelimited(ed.text.substring(7, 14))!!
        ed.text.replace(7, 14, table)
        assertEquals("before\n| a | b |\n| --- | --- |\n| 1 | 2 |\nafter\n", ed.text.toString())
        ed.undo()
        assertEquals("before\na,b\n1,2\nafter\n", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Convert Selection to Table\", \"\") { markdownTableFromSelection() }"))
        assertTrue(act.contains("\"markdown.tableFromSelection\" to { markdownTableFromSelection() }"))
        val helper = Regex("private fun markdownTableFromSelection\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"markdown.tableFromSelection\", \"Select the CSV or TSV lines first\"); return }"))
        assertTrue(helper.contains("MdTable.fromDelimited(ed.text.substring(c.left, c.right))"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No table there: select comma- or tab-separated lines\""))
    }
}
