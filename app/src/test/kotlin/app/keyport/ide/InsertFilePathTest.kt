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
 * EDIT: INSERT CURRENT FILE NAME / PATH - the active tab's basename or full device path inserted at the caret (or over
 * the selection) so a note, commit message or shell command can reference the open file without typing its path.
 *
 * The pure insertAtCaret replaces/inserts in one batch, puts the caret after the inserted text and is one undo; an
 * empty text is refused. The command reads the same DocPath rules Copy Path uses and marks the doc dirty.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class InsertFilePathTest {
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

    @Test fun anInsertAtTheCaretLandsBeforeTheRestAndPutsTheCaretAfterIt() {
        val ed = editor("say  here")
        ed.setSelection(0, 4)
        assertTrue(EditOps.insertAtCaret(ed, "Main.kt"))
        assertEquals("say Main.kt here", ed.text.toString())
        assertEquals(11, ed.cursor.left)
        assertFalse(ed.cursor.isSelected)
    }

    @Test fun aSelectionIsReplacedAndOneUndoRestoresIt() {
        val ed = editor("see old")
        ed.setSelectionRegion(0, 4, 0, 7)
        assertTrue(EditOps.insertAtCaret(ed, "new.txt"))
        assertEquals("see new.txt", ed.text.toString())
        ed.undo()
        assertEquals("see old", ed.text.toString())
    }

    @Test fun emptyTextIsRefused() {
        val ed = editor("keep")
        ed.setSelection(0, 0)
        assertFalse(EditOps.insertAtCaret(ed, ""))
        assertEquals("keep", ed.text.toString())
    }

    @Test fun thePaletteRowsAndHandlerWiringExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert Current File Name\", \"\") { insertFileInfo(false) }"))
        assertTrue(act.contains("Cmd(\"Edit: Insert Current File Path\", \"\") { insertFileInfo(true) }"))
        assertTrue(act.contains("\"edit.insertFileName\" to { insertFileInfo(false) }"))
        assertTrue(act.contains("\"edit.insertFilePath\" to { insertFileInfo(true) }"))
        val helper = Regex("private fun insertFileInfo\\(fullPath: Boolean\\) \\{([\\s\\S]{0,1000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val text = if (fullPath) DocPath.full(doc.uri?.toString(), doc.name) else DocPath.fileName(doc.name)"))
        assertTrue(helper.contains("EditOps.insertAtCaret(ed, text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("say(id, \"Inserted \$text\")"))
    }
}
