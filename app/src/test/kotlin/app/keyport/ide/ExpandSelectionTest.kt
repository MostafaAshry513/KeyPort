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
 * EXPAND SELECTION, STEP BY STEP: word, bracket pair, line, document - and never a step that is not bigger.
 *
 * The rule that makes the command usable is the last one: a step that would return the same range (or a smaller one) must fall
 * through to the next, or the key either does nothing or oscillates. The tests walk a real string from a caret to the whole
 * document, and then check the editor applies the same walk.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class ExpandSelectionTest {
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
        ed.measure(View.MeasureSpec.makeMeasureSpec(800, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 800, 600)
        return ed
    }

    @Test fun aCaretGrowsToItsWordThenTheBracketsThenTheLineThenEverything() {
        val text = "call(alpha)\nsecond\n"
        // Caret inside "alpha".
        val word = ExpandSelection.next(text, Sel(6, 6))!!
        assertEquals(Sel(5, 10), word)
        val brackets = ExpandSelection.next(text, word)!!
        assertEquals(Sel(4, 11), brackets)
        val line = ExpandSelection.next(text, brackets)!!
        assertEquals(Sel(0, 11), line)
        val all = ExpandSelection.next(text, line)!!
        assertEquals(Sel(0, text.length), all)
        // ... and then there is nothing left, which is what stops the command instead of looping.
        assertNull(ExpandSelection.next(text, all))
    }

    @Test fun aStepThatWouldNotGrowFallsThroughToTheNext() {
        // A selection that already covers the word and the brackets still grows to its line.
        val text = "call(alpha)\nsecond\n"
        assertEquals(Sel(0, 11), ExpandSelection.next(text, Sel(4, 11))!!)
        // A caret inside a word on a line with no brackets grows to the word, and the line it is on is the same range, so the
        // next step is the document - the walk skips what would not be bigger instead of returning the same range twice.
        val second = "first\nsecond\n"
        assertEquals(Sel(6, 12), ExpandSelection.next(second, Sel(8, 8))!!)     // "second"
        assertEquals(Sel(0, second.length), ExpandSelection.next(second, Sel(6, 12))!!)
    }

    @Test fun aSelectionOfTheWholeFileHasNowhereToGrow() {
        assertNull(ExpandSelection.next("abc", Sel(0, 3)))
        assertNull(ExpandSelection.next("", Sel(0, 0)))
    }

    @Test fun theEditorAppliesTheSameWalkAndSaysWhenItCannot() {
        val ed = editor("call(alpha)\nsecond\n")
        ed.setSelection(0, 6)
        assertTrue(ed.expandSelection())
        assertEquals("the word", "alpha", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertTrue(ed.expandSelection())
        // The pair around the word is the call's parentheses, not the whole call: the step is the innermost bracket around it.
        assertEquals("then the brackets", "(alpha)", ed.text.substring(ed.cursor.left, ed.cursor.right))
        // Grow to the document, then the next press refuses with a reason rather than doing nothing.
        while (ed.expandSelection()) { /* grow */ }
        var reason = ""
        ed.onCaretRefused = { reason = it }
        assertEquals(false, ed.expandSelection())
        assertEquals("The selection already covers the whole file", reason)
    }

    @Test fun thePaletteRowAndTheIdBothReachIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Expand Selection \\(word, brackets, line, all\\)\", \"\"\\) \\{ \\(editor as\\? KpEditor\\)\\?\\.expandSelection\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.expandSelection\" to { (editor as? KpEditor)?.expandSelection() }"))
    }
}
