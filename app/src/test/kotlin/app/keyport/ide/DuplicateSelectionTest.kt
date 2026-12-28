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

/** Edit: Duplicate Selection copies exactly the selected text after itself, selects the copy, and is one undo step. */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DuplicateSelectionTest {
    /**
     * Said on every offset assertion, because it is the reason the offsets are the assertion at all: this is not sora's
     * CodeEditor.duplicateSelection(boolean). Sora goes through commitText, which applies auto-indent and symbol-pair
     * completion, and the raw insert avoids that - so the copy is exactly the selected bytes and nothing else.
     */
    private val notSoraDuplicate = "the copy is offsets 5..10 and not a substring: this is not sora's " +
        "CodeEditor.duplicateSelection(boolean) - sora goes through commitText, which applies auto-indent and " +
        "symbol-pair completion, and the raw insert avoids that"

    /** The editor's production animator reads layout before an edit; Robolectric does not draw, and edits do not use it. */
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

    /**
     * The copy is the selected range 5..10, not "the word alpha" read back out of the buffer: an offset pair says where
     * the caret actually sits, and a substring check passes for a copy inserted anywhere else that happens to spell the
     * same thing.
     *
     * AND THIS IS NOT SORA'S CodeEditor.duplicateSelection(boolean), which is why the offsets after the copy are exact.
     * Sora goes through commitText, which applies auto-indent and symbol-pair completion to what it inserts; the raw
     * insert in EditOps.duplicateSelection avoids that, so the buffer is the original plus a byte-for-byte copy.
     */
    @Test fun selectionIsCopiedAfterItselfAndTheCopyIsSelected() {
        val ed = editor("alpha beta")
        ed.setSelectionRegion(0, 0, 0, 5)
        assertTrue(EditOps.duplicateSelection(ed))
        assertEquals("alphaalpha beta", ed.text.toString())
        assertEquals(notSoraDuplicate, 5, ed.cursor.left)
        assertEquals(notSoraDuplicate, 10, ed.cursor.right)
    }

    @Test fun aMultilineSelectionIsCopiedByteForByte() {
        val ed = editor("one\ntwo tail")
        ed.setSelectionRegion(0, 0, 1, 3)
        assertTrue(EditOps.duplicateSelection(ed))
        assertEquals("one\ntwoone\ntwo tail", ed.text.toString())
    }

    @Test fun oneUndoRemovesTheCopy() {
        val ed = editor("alpha beta")
        ed.setSelectionRegion(0, 0, 0, 5)
        assertTrue(EditOps.duplicateSelection(ed))
        ed.undo()
        assertEquals("one undo step returns the original text", "alpha beta", ed.text.toString())
    }

    /**
     * PRODUCT DECISION, not a conflict resolution, taken by the project owner on 27 Dec 2026: with no selection,
     * Edit: Duplicate Selection selects the word under the caret and duplicates it (main's ed.selectWord path)
     * instead of refusing with "Select text to duplicate".
     */
    @Test fun duplicateSelectionWithNoSelectionTakesTheWordUnderTheCaret() {
        val ed = editor("alpha beta")
        ed.setSelection(0, 2)
        assertTrue(EditOps.duplicateSelection(ed))
        assertEquals("alphaalpha beta", ed.text.toString())
        assertTrue("the copy of the word is selected", ed.cursor.isSelected)
        assertEquals("alpha", ed.text.substring(ed.cursor.left, ed.cursor.right))
    }

    @Test fun paletteEntryCallsTheSelectionOperation() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            "the palette exposes Edit: Duplicate Selection with Shift+Alt+D and wires it to EditOps.duplicateSelection",
            Regex("Cmd\\(\"Edit: Duplicate Selection\", id = \"edit.duplicateSelection\", \"Shift\\+Alt\\+D\".*EditOps\\.duplicateSelection\\(it\\)").containsMatchIn(src),
        )
    }

    @Test fun theChordIsInTheDefaultsTableScopedToTheEditorAndGenerated() {
        val settings = File("src/main/kotlin/app/keyport/ide/Settings.kt").readText()
        assertTrue(settings.contains("\"shift+alt+d\" to \"edit.duplicateSelection\""))
        assertTrue(Regex("EDITOR_SCOPED: Set<String> = setOf\\(([\\s\\S]{0,900}?)\"edit\\.duplicateSelection\"").containsMatchIn(settings))
        val table = File("../tools/qa/keymap_defaults.txt").readText()
        assertTrue("the generated table carries the row", table.contains("shift+alt+d\tedit.duplicateSelection\trouter\teditor-scope"))
    }
}
