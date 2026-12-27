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
 * SELECT ALL OCCURRENCES: every match becomes a caret, so one edit lands in all of them.
 *
 * Ctrl+D already walks to the next occurrence one at a time; this is the other half - take the ones that exist. The pure half
 * checks the matching rules (non-overlapping, in order, capped) and the word the command picks up from the caret; the editor half
 * checks that the carets really are there and that typing writes at each.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SelectAllOccurrencesTest {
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

    @Test fun everyNonOverlappingMatchBecomesASelectionInDocumentOrder() {
        assertEquals(listOf(Sel(0, 1), Sel(4, 5), Sel(8, 9)), MultiOps.allOccurrences("a b a b a", "a"))
        // "aa" in "aaaa" is two matches, not three: the ranges never overlap, or normalize would merge them.
        assertEquals(listOf(Sel(0, 2), Sel(2, 4)), MultiOps.allOccurrences("aaaa", "aa"))
        assertEquals(emptyList<Sel>(), MultiOps.allOccurrences("abc", ""))
        assertEquals(emptyList<Sel>(), MultiOps.allOccurrences("abc", "z"))
    }

    @Test fun theCapStopsTheList() {
        assertEquals(3, MultiOps.allOccurrences("x x x x x", "x", limit = 3).size)
        assertEquals(emptyList<Sel>(), MultiOps.allOccurrences("x", "x", limit = 0))
    }

    @Test fun theWordUnderTheCaretIsWhatGetsMatched() {
        assertEquals(0 to 5, MultiOps.wordAt("alpha beta", 2))     // inside a word
        assertEquals(0 to 5, MultiOps.wordAt("alpha beta", 5))     // the left side wins at a boundary
        assertEquals(6 to 10, MultiOps.wordAt("alpha beta", 7))
        // A caret in a run of spaces is not in a word at all.
        assertNull(MultiOps.wordAt("alpha   beta", 6))
        assertNull(MultiOps.wordAt("  ", 1))
        // An offset past the end is clamped to the end, which is inside the last word, so it answers that word.
        assertEquals(6 to 10, MultiOps.wordAt("alpha beta", 11))
        // A word with marks is one word, not two: the harakat belong to the letters, so the word runs to the end of the text.
        val arabic = "alpha مَرْحَبً"
        assertEquals(arabic.length, 14)
        assertEquals(6 to 14, MultiOps.wordAt(arabic, 8))
    }

    @Test fun everyOccurrenceGetsACaretAndOneEditLandsInAllOfThem() {
        val ed = editor("a b a b a")
        ed.setSelection(0, 1)
        assertEquals(3, ed.selectAllOccurrences())
        assertEquals("the primary is the first occurrence", 0, ed.cursor.left)
        assertEquals(1, ed.cursor.right)
        assertEquals(listOf(Sel(4, 5), Sel(8, 9)), ed.extras)
        ed.type("x")
        assertEquals("x b x b x", ed.text.toString())
    }

    @Test fun aCaretInTheWhitespaceSaysWhatToDoInsteadOfSelectingEverything() {
        val ed = editor("a   b")
        var reason = ""
        ed.onCaretRefused = { reason = it }
        // A caret in the gap between the two words, with nothing selected: there is no word to match.
        ed.setSelectionRegion(0, 2, 0, 2)
        assertEquals(0, ed.selectAllOccurrences())
        assertEquals("Put the caret in a word, or select the text to match", reason)
        assertTrue(ed.extras.isEmpty())
    }

    @Test fun thePaletteRowAndTheIdBothReachIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Select All Occurrences\", \"\"\\) \\{ selectAllOccurrences\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.selectAllOccurrences\" to { selectAllOccurrences() }"))
        assertTrue("the count is reported on the status line", Regex("say\\(\"edit\\.selectAllOccurrences\", \"\\\$n occurrences selected\"\\)").containsMatchIn(act))
    }
}
