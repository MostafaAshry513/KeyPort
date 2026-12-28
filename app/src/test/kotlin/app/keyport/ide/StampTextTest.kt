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
 * EDIT: INSERT DATE / INSERT DATE AND TIME - the stamp is a fixed-width ISO shape decided by `StampText` (the clock is
 * read by the handler, so the shape is what a JVM test can pin down), inserted at the caret or over the selection in
 * one undo step.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class StampTextTest {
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

    // ---- the stamp shape ----------------------------------------------------------------------------------------

    @Test fun theDateIsPaddedIsoAndSortsAsText() {
        assertEquals("2026-12-28", StampText.date(2026, 12, 28))
        assertEquals("2026-01-05", StampText.date(2026, 1, 5))
        assertEquals("the year is always four wide", "0999-01-01", StampText.date(999, 1, 1))
    }

    @Test fun theDateTimeCarriesTheTimeAfterASpace() {
        assertEquals("2026-12-28 03:05", StampText.dateTime(2026, 12, 28, 3, 5))
        assertEquals("2026-12-28 23:59", StampText.dateTime(2026, 12, 28, 23, 59))
        assertEquals("midnight is padded", "2026-12-28 00:00", StampText.dateTime(2026, 12, 28, 0, 0))
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun theStampIsInsertedAtTheCaretAndOneUndoRemovesIt() {
        val ed = editor("note: ")
        select(ed, 6, 6)
        assertTrue(EditOps.insertAtCaret(ed, StampText.date(2026, 12, 28)))
        assertEquals("note: 2026-12-28", ed.text.toString())
        assertEquals("the caret is after the stamp", 16, ed.cursor.left)
        ed.undo()
        assertEquals("note: ", ed.text.toString())
    }

    @Test fun theStampReplacesASelection() {
        val ed = editor("TODO")
        select(ed, 0, 4)
        assertTrue(EditOps.insertAtCaret(ed, StampText.dateTime(2026, 12, 28, 3, 5)))
        assertEquals("2026-12-28 03:05", ed.text.toString())
        assertEquals(16, ed.cursor.left)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert Date\", \"\") { insertStamp(false) }"))
        assertTrue(act.contains("Cmd(\"Edit: Insert Date and Time\", \"\") { insertStamp(true) }"))
        assertTrue(act.contains("\"edit.insertDate\" to { insertStamp(false) }"))
        assertTrue(act.contains("\"edit.insertDateTime\" to { insertStamp(true) }"))
        val helper = Regex("private fun insertStamp\\(withTime: Boolean\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("java.time.LocalDateTime.now()"))
        assertTrue(helper.contains("StampText.dateTime(now.year, now.monthValue, now.dayOfMonth, now.hour, now.minute)"))
        assertTrue(helper.contains("StampText.date(now.year, now.monthValue, now.dayOfMonth)"))
        assertTrue(helper.contains("EditOps.insertAtCaret(ed, text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("say(id, \"Inserted \$text\")"))
    }
}
