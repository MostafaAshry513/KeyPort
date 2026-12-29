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

    /**
     * THE STRONGER TIE: the body a test actually CAPTURES must be the body the handler actually has.
     *
     * The length check above cannot see a capture that stops early for a reason other than length - a lazy `{0,N}?` finds
     * its terminator at the FIRST `\n    }` inside the captured span, so a handler whose body contains a nested block that
     * closes at that indent is captured in part while the window is still wide enough. That happened to `NameCommentTest`
     * when a comment was added to `insertNameComment`: the window was fine, the capture was not, and this guard passed.
     *
     * So this test runs each test's own pattern against `MainActivity.kt` and compares what it captured to the real body.
     */
    @Test fun everyCaptureGrabsTheWholeHandlerBody() {
        val main = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val bodies = handlerBodies(main)
        val wrong = ArrayList<String>()
        var checked = 0
        for (f in File("src/test/kotlin/app/keyport/ide").listFiles().orEmpty().filter { it.name.endsWith(".kt") }) {
            for (line in f.readLines()) {
                if (!line.contains("Regex(\"private fun ")) continue
                val name = Regex("private fun ([A-Za-z0-9_]+)").find(line)?.groupValues?.get(1) ?: continue
                val body = bodies[name] ?: continue
                // The pattern as the Kotlin source writes it: unescape the doubled backslashes and nothing else, which is
                // what these literals use (\\(, \\{, [\\s\\S]).
                val raw = line.substringAfter("Regex(\"").substringBeforeLast("\")")
                val pattern = raw.replace("\\\\", "\\")
                val captured = runCatching { Regex(pattern).find(main)?.groupValues?.getOrNull(1) }.getOrNull() ?: continue
                checked++
                // THE CAPTURE ENDS AT THE TERMINATOR, so it is legitimately shorter than the brace-matched body by
                // `\n    }` - six characters. Anything MORE than that missing means the lazy match stopped at an inner
                // block, which is the failure this test exists for.
                val missing = body - captured.length
                if (!main.contains(captured) || missing > 8) {
                    wrong.add("${f.name}: $name captured=${captured.length} body=$body missing=$missing")
                }
            }
        }
        assertTrue("no captures could be evaluated - the test tree moved", checked > 50)
        assertTrue("a test captured only part of the handler it names, so it is asserting against a truncated body:\n  " +
            wrong.joinToString("\n  "), wrong.isEmpty())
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
