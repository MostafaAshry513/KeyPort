package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * Shift+Alt+A is the dedicated block-comment command. Ctrl+/ still prefers a line prefix where the language has one,
 * so a C-family file needs this command to reach `/* */`; HTML, XML, CSS and Markdown already had a block fallback.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class BlockCommentTest {
    /**
     * The production cursor animator asks the layout for the caret position before an edit, and the renderer's line
     * buffer is only filled by a draw. Robolectric never draws the view, so the animator would take the test down
     * before the edit code ran; the edit path itself does not use the animator.
     */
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

    @Test fun cFamilySelectionIsWrappedAndUnwrapped() {
        val ed = editor("alpha\nbeta")
        ed.setSelectionRegion(0, 0, 1, 4)
        assertTrue(EditOps.toggleBlockComment(ed, "source.kotlin"))
        assertEquals("/*alpha\nbeta*/", ed.text.toString())
        assertTrue(EditOps.toggleBlockComment(ed, "source.kotlin"))
        assertEquals("alpha\nbeta", ed.text.toString())
    }

    @Test fun theLinesIndentationStaysOutsideTheMarkers() {
        val ed = editor("    val x = 1")
        ed.setSelection(0, 0)
        assertTrue(EditOps.toggleBlockComment(ed, "source.kotlin"))
        assertEquals("    /*val x = 1*/", ed.text.toString())
        assertTrue(EditOps.toggleBlockComment(ed, "source.kotlin"))
        assertEquals("    val x = 1", ed.text.toString())
    }

    @Test fun htmlUsesMarkupDelimiters() {
        val ed = editor("<p>x</p>")
        ed.setSelection(0, 0)
        assertTrue(EditOps.toggleBlockComment(ed, "text.html.basic"))
        assertEquals("<!--<p>x</p>-->", ed.text.toString())
        assertTrue(EditOps.toggleBlockComment(ed, "text.html.basic"))
        assertEquals("<p>x</p>", ed.text.toString())
    }

    @Test fun ctrlSlashStillPrefersLineCommentsInCFamily() {
        val ed = editor("val x = 1")
        ed.setSelection(0, 0)
        assertTrue(EditOps.toggleComment(ed, "source.kotlin"))
        assertEquals("// val x = 1", ed.text.toString())
    }

    @Test fun aLanguageWithoutBlockDelimitersIsRefusedAndLeftAlone() {
        val ed = editor("x = 1")
        ed.setSelection(0, 0)
        assertFalse(EditOps.toggleBlockComment(ed, "source.python"))
        assertEquals("x = 1", ed.text.toString())
    }
}
