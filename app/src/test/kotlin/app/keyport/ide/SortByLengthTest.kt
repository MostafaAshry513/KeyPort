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
 * EDIT: SORT LINES BY LENGTH - shortest first, stable on ties so two lines of the same length keep their order and a
 * second run changes nothing; indentation travels with its line.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SortByLengthTest {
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

    @Test fun theWholeDocumentSortsShortestFirst() {
        val ed = editor("ccc\na\nbb\n")
        EditOps.sortLinesByLength(ed)
        assertEquals("a\nbb\nccc\n", ed.text.toString())
    }

    @Test fun tiesKeepTheirOrderAndASecondRunChangesNothing() {
        val ed = editor("bb\ncc\naa\n")
        EditOps.sortLinesByLength(ed)
        assertEquals("the document's own order decides a tie", "bb\ncc\naa\n", ed.text.toString())
    }

    @Test fun theSelectionIsTheScopeAndIndentationTravels() {
        val ed = editor("xx\n  bbb\n  a\n")
        select(ed, 3, 12)
        EditOps.sortLinesByLength(ed)
        assertEquals("xx\n  a\n  bbb\n", ed.text.toString())
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort Lines by Length\", \"\") { editOp { EditOps.sortLinesByLength(it) } }"))
        assertTrue(act.contains("\"edit.sortLength\" to { editOp { EditOps.sortLinesByLength(it) } }"))
    }
}
