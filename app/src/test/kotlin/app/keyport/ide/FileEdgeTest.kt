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
 * GO TO START / END OF FILE FROM THE PALETTE - the two ends of a long document without a Home/End key, which is the only
 * keyboard a phone has. These drive a real KpEditor: the caret must land at 0:0 and after the last character, a selection
 * must collapse, and the final empty line a trailing newline leaves is the end typing continues at.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class FileEdgeTest {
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

    @Test fun endLandsAfterTheLastCharacterOfTheLastLine() {
        val ed = editor("one\ntwo\nthree")
        ed.setSelection(1, 1)
        ed.gotoFileEnd()
        assertEquals(2, ed.cursor.leftLine)
        assertEquals(5, ed.cursor.leftColumn)
        assertFalse("a jump collapses any selection", ed.cursor.isSelected)
    }

    @Test fun startLandsAtTheFirstColumnOfTheFirstLine() {
        val ed = editor("one\ntwo\nthree")
        ed.setSelectionRegion(2, 1, 2, 4)
        ed.gotoFileStart()
        assertEquals(0, ed.cursor.leftLine)
        assertEquals(0, ed.cursor.leftColumn)
        assertFalse(ed.cursor.isSelected)
    }

    @Test fun aTrailingNewlineEndsOnTheEmptyLastLineAtColumnZero() {
        val ed = editor("one\ntwo\n")
        ed.setSelection(0, 0)
        ed.gotoFileEnd()
        assertEquals(2, ed.cursor.leftLine)
        assertEquals(0, ed.cursor.leftColumn)
    }

    @Test fun bothPaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            Regex("Cmd\\(\"Go: Go to Start of File\", \"\"\\) \\{ editOp \\{ \\(it as\\? KpEditor\\)\\?\\.gotoFileStart\\(\\) } }").containsMatchIn(act),
        )
        assertTrue(
            Regex("Cmd\\(\"Go: Go to End of File\", \"\"\\) \\{ editOp \\{ \\(it as\\? KpEditor\\)\\?\\.gotoFileEnd\\(\\) } }").containsMatchIn(act),
        )
        assertTrue(Regex("\"goto\\.fileStart\" to \\{").containsMatchIn(act))
        assertTrue(Regex("\"goto\\.fileEnd\" to \\{").containsMatchIn(act))
    }
}
