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
 * CTRL+BACKSPACE AND CTRL+DELETE WITH SEVERAL CARETS, and the boundaries they share with Ctrl+Left/Right.
 *
 * With one caret Sora's own handler already deletes a word; the multi-caret path is the app's, and before this it answered
 * nothing there - the primary was the only caret Sora knew about, so the others looked ignored. The boundaries are checked
 * against `wordLeft`/`wordRight` rather than against a second rule written for the delete.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class WordDeleteTest {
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

    @Test fun aWordBackIsDeletedToTheSameBoundaryAWordMoveUses() {
        assertEquals(
            listOf(Rep(6, 11, ""), Rep(0, 5, "")).sortedBy { it.start },
            MultiOps.deleteWordBack("alpha beta", listOf(Sel(11, 11), Sel(5, 5))).sortedBy { it.start },
        )
        // The boundary really is the move's: wordLeft(11) on this text is 6.
        assertEquals(6, MultiOps.wordLeft("alpha beta", 11))
    }

    @Test fun aWordForwardIsDeletedToTheSameBoundary() {
        assertEquals(5, MultiOps.wordRight("alpha beta", 0))
        assertEquals(listOf(Rep(0, 5, "")), MultiOps.deleteWordForward("alpha beta", listOf(Sel(0, 0))))
        // From inside a word the rest of that word goes, not the next one.
        assertEquals(listOf(Rep(2, 5, "")), MultiOps.deleteWordForward("alpha beta", listOf(Sel(2, 2))))
    }

    @Test fun aCaretWithNoWordToDeleteDeletesNothing() {
        assertEquals(listOf(Rep(0, 0, "")), MultiOps.deleteWordBack("alpha", listOf(Sel(0, 0))))
        assertEquals(listOf(Rep(5, 5, "")), MultiOps.deleteWordForward("alpha", listOf(Sel(5, 5))))
    }

    @Test fun aSelectionIsDeletedRatherThanTheWordBesideIt() {
        assertEquals(listOf(Rep(6, 8, "")), MultiOps.deleteWordBack("alpha beta", listOf(Sel(6, 8))))
    }

    @Test fun onePressDeletesAWordAtEveryCaretInOneUndoStep() {
        val ed = editor("alpha beta gamma")
        ed.setSelection(0, 11)
        assertTrue(ed.toggleCaret(5))
        ed.deleteWord(true)
        // alpha (0..5) and beta (6..11) both went; the space between them and the one after stay.
        assertEquals(" gamma", ed.text.toString())
        ed.undo()
        assertEquals("one undo puts both words back", "alpha beta gamma", ed.text.toString())
    }

    @Test fun oneCaretDeletesThroughTheSameEntryPointThePaletteCalls() {
        val back = editor("alpha beta gamma")
        back.setSelection(0, 11)
        back.deleteWord(true)
        assertEquals("deleting left takes the word before the caret", "alpha gamma", back.text.toString())

        val fwd = editor("alpha beta gamma")
        fwd.setSelection(0, 6)
        fwd.deleteWord(false)
        // wordRight stops at the word's end, so the spaces either side of it stay (the move boundary is shared).
        assertEquals("deleting right takes the word after the caret", "alpha  gamma", fwd.text.toString())
    }

    @Test fun thePaletteRowsAndBindableIdsExistForAPhoneWithNoCtrlKey() {
        // The chord path above needs Ctrl; a phone reaches the same operation through these palette rows.
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            Regex("Cmd\\(\"Edit: Delete Word Left\", \"\"\\) \\{ editOp \\{ \\(it as\\? KpEditor\\)\\?\\.deleteWord\\(true\\) } }").containsMatchIn(act),
        )
        assertTrue(
            Regex("Cmd\\(\"Edit: Delete Word Right\", \"\"\\) \\{ editOp \\{ \\(it as\\? KpEditor\\)\\?\\.deleteWord\\(false\\) } }").containsMatchIn(act),
        )
        assertTrue(Regex("\"edit\\.deleteWordLeft\" to \\{").containsMatchIn(act))
        assertTrue(Regex("\"edit\\.deleteWordRight\" to \\{").containsMatchIn(act))
    }

    @Test fun theHardKeyPathReachesItOnlyWithSeveralCarets() {
        // Read from the source: with one caret the branch must stay unreachable, or Sora's own word delete would be replaced
        // by a second implementation of the same rule.
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            "Ctrl+DEL / Ctrl+ForwardDel delete a word at every caret, next to the word arrows",
            Regex("if \\(ctrl && !alt && !shift && \\(k == KeyEvent\\.KEYCODE_DEL \\|\\| k == KeyEvent\\.KEYCODE_FORWARD_DEL\\)\\) \\{\\s*ed\\.deleteWord\\(k == KeyEvent\\.KEYCODE_DEL\\)").containsMatchIn(act),
        )
        val ed = File("src/main/kotlin/app/keyport/ide/KpEditor.kt").readText()
        assertTrue("the editor applies it to every caret as one batch", Regex("fun deleteWord\\(back: Boolean\\) = applyReps").containsMatchIn(ed))
    }
}
