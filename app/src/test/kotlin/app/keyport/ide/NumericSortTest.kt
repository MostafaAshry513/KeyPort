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
 * EDIT: SORT LINES NUMERICALLY - numbers ordered by VALUE (10 after 2, long integers exact with BigDecimal), numeric
 * lines before the lines that are not numbers; non-numeric lines keep the Sort Lines case-insensitive text order.
 * The editor half pins the Sort Lines scope rule (selection or whole document, trailing empty line excluded), one
 * undo, and the palette/id wiring.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class NumericSortTest {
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

    @Test fun numbersAreOrderedByValueNotLexically() {
        val lines = listOf("10", "2", "1", "-3", "2.5")
        assertEquals(listOf("-3", "1", "2", "2.5", "10"), EditOps.sortBlockNumeric(lines, false))
        assertEquals(listOf("10", "2.5", "2", "1", "-3"), EditOps.sortBlockNumeric(lines, true))
    }

    @Test fun longIntegersAreComparedExactly() {
        // Double would round these two to the same value.
        val a = "100000000000000000001"
        val b = "100000000000000000000"
        assertEquals(listOf(b, a), EditOps.sortBlockNumeric(listOf(a, b), false))
        assertEquals(listOf(a, b), EditOps.sortBlockNumeric(listOf(a, b), true))
    }

    @Test fun numericLinesComeBeforeTextAndTextKeepsItsCaseInsensitiveOrder() {
        assertEquals(listOf("2", "10", "a", "Beta", "z"), EditOps.sortBlockNumeric(listOf("z", "10", "a", "2", "Beta"), false))
        assertEquals(listOf("10", "2", "z", "Beta", "a"), EditOps.sortBlockNumeric(listOf("z", "10", "a", "2", "Beta"), true))
    }

    @Test fun textThatOnlyStartsWithANumberIsNotANumber() {
        // "10ms" and "2ms" are text, not numbers: the numeric "10" comes first, then the text lines in text order.
        assertEquals(listOf("10", "10ms", "2ms"), EditOps.sortBlockNumeric(listOf("10ms", "10", "2ms"), false))
    }

    @Test fun wholeDocumentSortsNumericallyWithTrailingNewlineKept() {
        val ed = editor("10\n2\n1\n")
        ed.setSelection(0, 0)
        EditOps.sortLinesNumeric(ed, false)
        assertEquals("1\n2\n10\n", ed.text.toString())
    }

    @Test fun aSelectionIsTheOnlyScopeAndOneUndoRestoresIt() {
        val ed = editor("10\nfoo\n2\nbar\n1\n")
        ed.setSelectionRegion(0, 0, 1, 3) // "10" and "foo"
        EditOps.sortLinesNumeric(ed, false)
        assertEquals("10\nfoo\n2\nbar\n1\n", ed.text.toString()) // already in order
        ed.setSelectionRegion(0, 0, 1, 3)
        ed.setText("10\nfoo\n2\nbar\n1\n")
        ed.setSelectionRegion(2, 0, 4, 1) // "2", "bar", "1"
        EditOps.sortLinesNumeric(ed, false)
        assertEquals("10\nfoo\n1\n2\nbar\n", ed.text.toString())
        ed.undo()
        assertEquals("10\nfoo\n2\nbar\n1\n", ed.text.toString())
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort Lines Numerically Ascending\", \"\") { editOp { EditOps.sortLinesNumeric(it, false) } }"))
        assertTrue(act.contains("Cmd(\"Edit: Sort Lines Numerically Descending\", \"\") { editOp { EditOps.sortLinesNumeric(it, true) } }"))
        assertTrue(act.contains("\"edit.sortNumAsc\" to { editOp { EditOps.sortLinesNumeric(it, false) } }"))
        assertTrue(act.contains("\"edit.sortNumDesc\" to { editOp { EditOps.sortLinesNumeric(it, true) } }"))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(Regex("fun sortLinesNumeric\\(ed: CodeEditor, desc: Boolean\\) \\{[\\s\\S]{0,900}?beginBatchEdit\\(\\)[\\s\\S]{0,300}?endBatchEdit\\(\\)").containsMatchIn(ops))
    }
}
