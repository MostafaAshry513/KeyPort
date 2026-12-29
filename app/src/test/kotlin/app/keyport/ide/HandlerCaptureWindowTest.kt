package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A WIRING TEST THAT CAPTURES A HANDLER'S BODY MUST HAVE A WINDOW WIDE ENOUGH TO SEE ALL OF IT.
 *
 * Many tests in this tree assert against a handler's source with
 * `Regex("private fun name\\(\\) \\{([\\s\\S]{0,N}?)…")`. The window is a character count, and nothing ties it to the
 * handler it captures: when the handler grows past N the regex still matches, the test still passes, and it is asserting
 * against a TRUNCATED body - which is how `MdTableColumnTest` stopped testing the end of its handler and was only found
 * when a comment pushed the body past 2200 characters.
 *
 * This test is the tie. It reads the handlers out of `MainActivity.kt`, reads every capture window out of the test
 * sources, and fails when a window is smaller than the body it captures, naming both numbers.
 */
class HandlerCaptureWindowTest {
    @Test fun everyCaptureWindowIsWiderThanTheHandlerItCaptures() {
        val main = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val bodies = handlerBodies(main)
        assertTrue("no handlers were parsed out of MainActivity.kt - the parser is out of date", bodies.size > 100)
        val tooSmall = ArrayList<String>()
        var checked = 0
        for (f in File("src/test/kotlin/app/keyport/ide").listFiles().orEmpty().filter { it.name.endsWith(".kt") }) {
            for (line in f.readLines()) {
                if (!line.contains("Regex(\"private fun ")) continue
                val name = Regex("private fun ([A-Za-z0-9_]+)").find(line)?.groupValues?.get(1) ?: continue
                val window = Regex("\\{0,(\\d+)\\}").find(line)?.groupValues?.get(1)?.toIntOrNull() ?: continue
                val body = bodies[name] ?: continue
                checked++
                if (body > window) tooSmall.add("${f.name}: $name window=$window body=$body")
            }
        }
        assertTrue("no capture windows were found - the test tree moved", checked > 50)
        assertTrue("a capture window is smaller than the handler it captures, so the test is asserting against a " +
            "truncated body:\n  " + tooSmall.joinToString("\n  "), tooSmall.isEmpty())
    }

    /** {name -> body length in characters} for every `private fun name(...) { ... }` in [text], brace-matched. */
    private fun handlerBodies(text: String): Map<String, Int> {
        val out = HashMap<String, Int>()
        for (m in Regex("private fun ([A-Za-z0-9_]+)\\(").findAll(text)) {
            val name = m.groupValues[1]
            val open = text.indexOf('{', m.range.last)
            if (open < 0) continue
            var depth = 0
            for (i in open until text.length) {
                if (text[i] == '{') depth++
                else if (text[i] == '}') {
                    depth--
                    if (depth == 0) { out.putIfAbsent(name, i - open); break }
                }
            }
        }
        return out
    }
}
