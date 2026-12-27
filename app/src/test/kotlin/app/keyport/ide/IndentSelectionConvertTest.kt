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
 * CONVERTING INDENTATION IN THE SELECTION ONLY - the follow-up to the whole-file converter: a file that mixes two
 * indentation styles (or a block pasted from elsewhere) can have just the lines that need it changed, and the rest of the
 * file keeps its bytes. These drive a real KpEditor so the selection boundary, the shared line range and the one-undo
 * batch are the product's own code, not a copy of it.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class IndentSelectionConvertTest {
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

    @Test fun selectedLinesOnlyChangeAndTheRestOfTheFileKeepsItsBytes() {
        val ed = editor("\tone\n\ttwo\n\tthree\n")
        ed.setSelectionRegion(1, 0, 1, 4)
        val n = EditOps.convertIndentSelection(ed, true, 4)
        assertEquals("only the selected line changed", 1, n)
        assertEquals("\tone\n    two\n\tthree\n", ed.text.toString())
    }

    @Test fun tabsComeBackOnlyWhereTheSelectionWholeGroupsAllow() {
        val ed = editor("    a\n    b\n    c\n")
        ed.setSelectionRegion(0, 0, 1, 5)
        val n = EditOps.convertIndentSelection(ed, false, 4)
        assertEquals(2, n)
        assertEquals("\ta\n\tb\n    c\n", ed.text.toString())
    }

    @Test fun aSelectionEndingAtColumnZeroDoesNotTakeTheNextLine() {
        // Selecting to the start of line two selects line one and the newline, not line two's indentation.
        val ed = editor("\ta\n\tb\n\tc\n")
        ed.setSelectionRegion(0, 0, 1, 0)
        val n = EditOps.convertIndentSelection(ed, true, 4)
        assertEquals(1, n)
        assertEquals("    a\n\tb\n\tc\n", ed.text.toString())
    }

    @Test fun noSelectionConvertsTheCaretLineAlone() {
        val ed = editor("\ta\n\tb\n\tc\n")
        ed.setSelection(1, 2)
        val n = EditOps.convertIndentSelection(ed, true, 4)
        assertEquals(1, n)
        assertEquals("\ta\n    b\n\tc\n", ed.text.toString())
    }

    @Test fun alignmentAndTrailingWhitespaceInASelectedLineSurvive() {
        val ed = editor("\tif (a) {\t  }  \n\tnext\n")
        ed.setSelectionRegion(0, 0, 0, 6)
        EditOps.convertIndentSelection(ed, true, 4)
        assertEquals("    if (a) {\t  }  \n\tnext\n", ed.text.toString())
    }

    @Test fun theWholeDocumentConverterStillConvertsEveryLine() {
        val ed = editor("\ta\n\tb\n\tc\n")
        ed.setSelectionRegion(1, 0, 1, 2)
        val n = EditOps.convertIndent(ed, true, 4)
        assertEquals(3, n)
        assertEquals("    a\n    b\n    c\n", ed.text.toString())
    }

    @Test fun oneUndoRestoresOnlyTheLinesTheSelectionChanged() {
        val ed = editor("\ta\n\tb\n\tc\n")
        ed.setSelectionRegion(1, 0, 1, 2)
        EditOps.convertIndentSelection(ed, true, 4)
        assertEquals("\ta\n    b\n\tc\n", ed.text.toString())
        ed.undo()
        assertEquals("one undo step returns the selected line and leaves the rest", "\ta\n\tb\n\tc\n", ed.text.toString())
    }

    @Test fun theCommandsAndBindableIdsReachTheSelectionConverter() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            Regex("Cmd\\(\"Edit: Convert Selection Indentation to Spaces\", \"\"\\) \\{ editOp \\{ convertIndent\\(it, true, true\\) } }").containsMatchIn(src),
        )
        assertTrue(
            Regex("Cmd\\(\"Edit: Convert Selection Indentation to Tabs\", \"\"\\) \\{ editOp \\{ convertIndent\\(it, false, true\\) } }").containsMatchIn(src),
        )
        assertTrue(Regex("\"edit\\.indentSelectionToSpaces\" to \\{").containsMatchIn(src))
        assertTrue(Regex("\"edit\\.indentSelectionToTabs\" to \\{").containsMatchIn(src))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(
            "the selection conversion is one batch, so one undo takes all of it back",
            Regex("fun convertIndentSelection\\(ed: CodeEditor, toSpaces: Boolean, width: Int\\): Int \\{[\\s\\S]{0,700}?beginBatchEdit\\(\\)[\\s\\S]{0,700}?endBatchEdit\\(\\)").containsMatchIn(ops),
        )
    }
}
