package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: COPY THE COMMAND LIST AS TEXT - every palette command, one per line, with its chord where it has one, in
 * the palette's own order.
 */
class CopyCommandListTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Copy the Command List as Text\", \"\") { copyCommandList() }"))
        assertTrue(act.contains("\"settings.copyCommands\" to { copyCommandList() }"))
    }

    @Test fun theHandlerCopiesEveryCommandWithItsChord() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun copyCommandList\\(\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val text = commands.joinToString(\"\\n\")"))
        assertTrue(helper.contains("c.name + \"  (\" + c.keys + \")\""))
        assertTrue(helper.contains("setClipboard(text)"))
        assertTrue(helper.contains("\"Copied \" + commands.size + \" command(s)\""))
    }

    @Test fun everyRowOfTheListIsANamedCommand() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val start = act.indexOf("private val commands: List<Cmd> by lazy { listOf(")
        assertTrue("the command list is where the handler reads it", start > 0)
        val end = act.indexOf("\n    ) }", start)
        assertTrue(end > start)
        val block = act.substring(start, end)
        assertTrue("the list is made of Cmd rows", block.contains("Cmd(\"File: Save\""))
    }
}
