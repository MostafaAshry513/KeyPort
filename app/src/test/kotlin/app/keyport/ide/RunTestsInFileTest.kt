package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PYTHON: RUN TESTS IN CURRENT FILE - pytest on the whole file in the open tab, the companion to Run Nearest Test.
 *
 * The handler refuses a non-Python/no-document tab, requires a saved remote copy, runs `python3 -m pytest -q` on the
 * server path in its own folder, and for a local tab writes the buffer into a per-tab run folder under filesDir with
 * the file's sanitized own name before running pytest there in the local shell. The process itself is a device leg in
 * BLOCKED.md; this pins the wiring and the refusals.
 */
class RunTestsInFileTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Python: Run Tests in Current File\", \"\") { runTestsInFile() }"))
        assertTrue(act.contains("\"python.runTestsInFile\" to { runTestsInFile() }"))
    }

    @Test fun theHandlerRefusesMissingOrNonPythonAndRunsPytestOnTheServerFile() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTestsInFile\\(\\) \\{([\\s\\S]{0,1700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no document is refused", helper.contains("say(\"test.nodoc\", \"Run tests: no document open\")"))
        assertTrue("non-Python is refused", helper.contains("say(\"test.notpython\", \"Run tests works on .py files\")"))
        assertTrue("a dirty remote copy is refused", helper.contains("toast(\"Save first (Ctrl+S), the server copy is older\")"))
        assertTrue("runs pytest on the server path", helper.contains("runInTerminal(\"python3 -m pytest -q \" + shq(rp), rp.substringBeforeLast('/', \"/\").ifEmpty { \"/\" })"))
        assertTrue("names the run on the said channel", helper.contains("say(\"test.runFile\", \"pytest \" + doc.name)"))
    }

    @Test fun theLocalPathWritesTheBufferUnderAPerTabFolderWithItsOwnNameAndRunsLocally() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTestsInFile\\(\\) \\{([\\s\\S]{0,1700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("per-tab folder", helper.contains("java.io.File(filesDir, \"run/\" + doc.hotId.take(8))"))
        assertTrue("sanitized file name", helper.contains("doc.name.replace(Regex(\"[^A-Za-z0-9._-]\"), \"_\")"))
        assertTrue("writes the buffer", helper.contains("dest.writeText(doc.content.toString())"))
        assertTrue("write refusal is said", helper.contains("say(\"run.writefail\", \"Could not write \${dest.name}: \${e.message}\")"))
        assertTrue("runs pytest in the local shell", helper.contains("runInTerminal(\"python3 -m pytest -q \" + shq(dest.absolutePath), dir.absolutePath, local = true)"))
    }
}
