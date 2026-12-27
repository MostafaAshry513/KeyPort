package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SHOW COMPLETIONS - the Ctrl+Space request from the palette, for a phone keyboard with no Ctrl key.
 *
 * The popup itself belongs to the editor's completion component (word completion outside Python, jedi in Python), so
 * this pins that the new command asks that same component through requireCompletion and that the hardware shortcut
 * still does too; the popup rendering and Up/Down/Enter handling are the component's existing behaviour.
 */
class ShowCompletionsTest {
    @Test fun thePaletteCommandAndBindableIdAskTheEditorsCompletionComponent() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Show Completions\", \"\") { requestCompletions() }"))
        assertTrue(act.contains("\"edit.complete\" to { requestCompletions() }"))
        val helper = Regex("private fun requestCompletions\\(\\) \\{([\\s\\S]{0,300}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("asks Sora's EditorAutoCompletion", helper.contains("EditorAutoCompletion::class.java"))
        assertTrue("and actually requests completion", helper.contains("requireCompletion()"))
    }

    @Test fun theCtrlSpacePathStillReachesTheSameRequest() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("KeyEvent.KEYCODE_SPACE && event.isCtrlPressed"))
        assertTrue(act.contains("editor?.getComponent(io.github.rosemoe.sora.widget.component.EditorAutoCompletion::class.java)?.requireCompletion()"))
    }
}
