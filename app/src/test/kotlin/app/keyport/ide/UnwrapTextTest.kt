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
 * EDIT: UNWRAP SURROUNDING BRACKETS OR QUOTES - remove the pair that encloses the selection or the caret and keep the
 * text between it, in one undo step; nothing is removed when no pair is really there.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class UnwrapTextTest {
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

    // ---- the pure edit ------------------------------------------------------------------------------------------

    @Test fun thePairJustOutsideTheSelectionIsRemoved() {
        val e = UnwrapText.unwrap("x = \"abc\"", 5, 8)!!
        assertEquals(4, e.replaceStart)
        assertEquals(9, e.replaceEnd)
        assertEquals("abc", e.replacement)
        assertEquals(4, e.selStart)
        assertEquals(7, e.selEnd)
        assertEquals("a selection that carries the pair is the other case", "abc", UnwrapText.unwrap("x = \"abc\"", 4, 9)!!.replacement)
    }

    @Test fun aSelectionThatCarriesThePairLosesIt() {
        val e = UnwrapText.unwrap("\"abc\"", 0, 5)!!
        assertEquals("abc", e.replacement)
        assertEquals(0, e.selStart)
        assertEquals(3, e.selEnd)
        assertEquals("empty pair", "", UnwrapText.unwrap("()", 0, 2)!!.replacement)
        assertEquals("braces", "k", UnwrapText.unwrap("{k}", 0, 3)!!.replacement)
    }

    @Test fun aBareCaretBetweenAPairRemovesBoth() {
        val e = UnwrapText.unwrap("\"\"", 1, 1)!!
        assertEquals(0, e.replaceStart)
        assertEquals(2, e.replaceEnd)
        assertEquals("", e.replacement)
        assertEquals(0, e.selStart)
        assertEquals(0, e.selEnd)
        assertNull("a caret inside a pair with content is not between the pair", UnwrapText.unwrap("(ab)", 1, 1))
    }

    @Test fun onlyARealMatchingPairIsRemoved() {
        assertNull("no pair", UnwrapText.unwrap("abc", 1, 2))
        assertNull("half pair", UnwrapText.unwrap("(abc", 1, 3))
        assertNull("mismatched pair", UnwrapText.unwrap("(abc]", 1, 4))
        assertNull("apostrophe inside a word is not a pair", UnwrapText.unwrap("don't", 2, 3))
        assertNull("opener is not a closer", UnwrapText.unwrap(")abc(", 1, 4))
    }

    @Test fun everyPairKindIsHandled() {
        for ((open, close) in listOf("(" to ")", "[" to "]", "{" to "}", "\"" to "\"", "'" to "'", "`" to "`")) {
            val text = "${open}mid$close"
            assertEquals("pair $open$close", "mid", UnwrapText.unwrap(text, 1, 4)!!.replacement)
        }
    }

    // ---- the editor command -------------------------------------------------------------------------------------

    @Test fun theEditorRemovesThePairAroundTheSelectionAndOneUndoRestoresIt() {
        val ed = editor("x = \"abc\"")
        select(ed, 5, 8)
        assertTrue(EditOps.unwrapSurrounding(ed))
        assertEquals("x = abc", ed.text.toString())
        assertEquals("the bare word stays selected", 4, ed.cursor.left)
        assertEquals(7, ed.cursor.right)
        ed.undo()
        assertEquals("x = \"abc\"", ed.text.toString())
    }

    @Test fun theEditorRemovesThePairAroundABareCaret() {
        val ed = editor("f()")
        select(ed, 2, 2)
        assertTrue(EditOps.unwrapSurrounding(ed))
        assertEquals("f", ed.text.toString())
        assertEquals(1, ed.cursor.left)
        assertEquals("a bare caret stays bare", 1, ed.cursor.right)
    }

    @Test fun aCaretInsideAQuotedWordAsksForThatWordSPair() {
        val ed = editor("x = \"abc\"")
        select(ed, 6, 6)
        assertTrue(EditOps.unwrapSurrounding(ed))
        assertEquals("x = abc", ed.text.toString())
        assertEquals("the word is what stays selected", 4, ed.cursor.left)
        assertEquals(7, ed.cursor.right)
        ed.undo()
        assertEquals("x = \"abc\"", ed.text.toString())
    }

    @Test fun theEditorRefusesWhenNoPairSurroundsTheSelection() {
        val ed = editor("plain text")
        select(ed, 0, 5)
        assertFalse(EditOps.unwrapSurrounding(ed))
        assertEquals("plain text", ed.text.toString())
        assertEquals(0, ed.cursor.left)
        assertEquals(5, ed.cursor.right)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Unwrap Surrounding Brackets or Quotes\", \"\") { editOp { toast(if (EditOps.unwrapSurrounding(it)) \"Removed the surrounding pair\" else \"No brackets or quotes around the selection\") } }"))
        assertTrue(act.contains("\"edit.unwrap\" to { editOp { toast(if (EditOps.unwrapSurrounding(it)) \"Removed the surrounding pair\" else \"No brackets or quotes around the selection\") } }"))
    }
}
