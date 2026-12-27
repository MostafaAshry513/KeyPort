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
 * SHRINK SELECTION: the step back down the ladder Expand Selection climbs.
 *
 * The rule is that it lands on the step that was there before an overshoot - the largest thing on the ladder that is still
 * smaller than the selection and still contains the caret - and that the bottom of the ladder is the caret itself, after which
 * there is nothing left to give back.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class ShrinkSelectionTest {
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

    @Test fun theLineShrinksThroughItsInnermostPartToTheCaret() {
        val text = "call(alpha)\nsecond\n"
        // The head is the moving end, so Sel(0, 11) is the first line selected with the caret on its last character.
        val line = Sel(0, 11)
        val inside = ExpandSelection.previous(text, line)!!
        // BracketTools selects a pair's CONTENTS first and its delimiters on the next call, which is the step the bracket command
        // itself takes - so the shrink direction lands on the contents ("alpha"), not on "call(alpha)".
        assertEquals("the innermost part of the line", Sel(5, 10), inside)
        val caret = ExpandSelection.previous(text, inside)!!
        assertTrue("the bottom of the ladder is the caret", caret.empty)
        assertNull(ExpandSelection.previous(text, caret))
    }

    @Test fun aSelectionWithNothingSmallerCollapsesToTheCaret() {
        // A one-word selection on a line of its own: no bracket pair, and the line is the word, so the ladder's bottom is next.
        val text = "alpha\nbeta\n"
        assertEquals(Sel(2, 2), ExpandSelection.previous(text, Sel(0, 5).copy(head = 2)))
    }

    @Test fun nothingSelectedHasNothingToShrink() {
        assertNull(ExpandSelection.previous("alpha", Sel(2, 2)))
    }

    @Test fun theEditorWalksDownAndSaysWhenThereIsNothingLeft() {
        val ed = editor("call(alpha)\nsecond\n")
        ed.setSelectionRegion(0, 0, 1, 6)              // the whole thing, roughly: two lines
        var reason = ""
        ed.onCaretRefused = { reason = it }
        while (ed.shrinkSelection()) { /* walk down */ }
        assertTrue("it ends on a bare caret", ed.cursor.left == ed.cursor.right)
        assertEquals("Nothing is selected to shrink", reason)
    }

    @Test fun thePaletteRowAndTheIdBothReachIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Shrink Selection\", \"\"\\) \\{ \\(editor as\\? KpEditor\\)\\?\\.shrinkSelection\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.shrinkSelection\" to { (editor as? KpEditor)?.shrinkSelection() }"))
    }
}
