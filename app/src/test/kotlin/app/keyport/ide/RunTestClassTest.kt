package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PYTHON: RUN TEST CLASS AT CARET - pytest on the whole Test* class around the caret, without the nearest only test.
 *
 * The handler reads the caret line and asks PyTestTarget.findClass; the remote/local execution body is the same
 * runPythonTestTarget Run Nearest Test uses, with the node id being the class name (`path::ClassName`). The actual
 * process is a device leg in BLOCKED.md; the wiring and refusals are read from the source here.
 */
class RunTestClassTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Python: Run Test Class at Caret\", \"\") { runTestClassAtCaret() }"))
        assertTrue(act.contains("\"python.runTestClass\" to { runTestClassAtCaret() }"))
    }

    @Test fun theHandlerUsesFindClassAndTheSharedTargetRunner() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val handler = Regex("private fun runTestClassAtCaret\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(handler.contains("say(\"test.nodoc\", \"Run test class: no document open\")"))
        assertTrue(handler.contains("say(\"test.notpython\", \"Run test class works on .py files\")"))
        assertTrue(handler.contains("val caret = editor?.cursor?.leftLine ?: doc.caretLine"))
        assertTrue(handler.contains("PyTestTarget.findClass(doc.content.toString(), caret)"))
        assertTrue(handler.contains("say(\"test.noclass\", \"Run test class: \" + found.reason)"))
        assertTrue(handler.contains("runPythonTestTarget(doc, target, \"test.runClass\")"))
    }

    @Test fun theSharedRunnerKeepsRemoteAndLocalNodeIdsAndTheNearestCommandStillUsesIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val nearest = Regex("private fun runNearestTest\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("nearest still finds the enclosing test", nearest.contains("val found = PyTestTarget.find(doc.content.toString(), caret)"))
        assertTrue("nearest still uses the shared runner with its own tag", nearest.contains("runPythonTestTarget(doc, target, \"test.run\")"))
        val runner = Regex("private fun runPythonTestTarget\\(doc: Doc, target: PyTestTarget.Target, tag: String\\) \\{([\\s\\S]{0,1700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(runner.contains("val node = rp + \"::\" + target.nodeId"))
        assertTrue(runner.contains("runInTerminal(\"python3 -m pytest -q \" + shq(node), rp.substringBeforeLast('/', \"/\").ifEmpty { \"/\" })"))
        assertTrue(runner.contains("val node = dest.absolutePath + \"::\" + target.nodeId"))
        assertTrue(runner.contains("runInTerminal(\"python3 -m pytest -q \" + shq(node), dir.absolutePath, local = true)"))
        assertTrue(runner.contains("say(tag, \"pytest \" + target.nodeId)"))
        assertEquals(2, Regex("runPythonTestTarget\\(doc, target, \"test\\.").findAll(act).count())
    }
}
