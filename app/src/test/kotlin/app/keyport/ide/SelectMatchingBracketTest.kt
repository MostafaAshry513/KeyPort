package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * EDIT: SELECT TO MATCHING BRACKET - select the whole balanced pair (both brackets included) when the caret is on or
 * just beside a bracket, using the same comment-aware match Jump to Matching Bracket uses. No bracket there leaves
 * the selection alone and the palette says why.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class SelectMatchingBracketTest {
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

    @Test fun aCaretBeforeTheOpeningBracketSelectsTheWholePair() {
        val ed = editor("foo(bar[baz])")
        ed.setSelection(0, 3)
        assertTrue(EditOps.selectToMatchingBracket(ed))
        assertEquals("(bar[baz])", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun aCaretAfterTheClosingBracketSelectsTheSamePair() {
        val ed = editor("foo(bar[baz])")
        ed.setSelection(0, 13)
        assertTrue(EditOps.selectToMatchingBracket(ed))
        assertEquals("(bar[baz])", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun theInnermostBracketPairIsSelectedWhenTheCaretIsOnIt() {
        val ed = editor("foo(bar[baz])")
        ed.setSelection(0, 7)
        assertTrue(EditOps.selectToMatchingBracket(ed))
        assertEquals("[baz]", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun noBracketOrABracketInACommentIsRefusedWithoutChangingTheSelection() {
        val ed = editor("foo bar")
        ed.setSelection(0, 1)
        assertFalse(EditOps.selectToMatchingBracket(ed))
        assertFalse(ed.cursor.isSelected)

        val comment = editor("// (x)")
        comment.setSelection(0, 3)
        assertFalse(EditOps.selectToMatchingBracket(comment))
        assertFalse(comment.cursor.isSelected)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select to Matching Bracket\", \"\") { editOp { if (!EditOps.selectToMatchingBracket(it)) say(\"edit.selectMatchingBracket\", \"No matching bracket at the caret\") } }"))
        assertTrue(act.contains("\"edit.selectMatchingBracket\" to { editOp { if (!EditOps.selectToMatchingBracket(it)) say(\"edit.selectMatchingBracket\", \"No matching bracket at the caret\") } }"))
    }
}
