package app.keyport.ide

import java.io.File
import java.util.Random
import org.junit.Assert.*
import org.junit.Test

/** User snippet files: the shapes they come in, what is refused, and that nothing throws. */
class UserSnippetsTest {

    private fun one(json: String) = UserSnippets.parse(json)

    @Test fun objectForm() {
        val l = one("""{"If main":{"prefix":"ifmain","body":"if __name__ == \"__main__\":","description":"guard"}}""")
        assertTrue(l.skipped.isEmpty())
        assertEquals(1, l.snippets.size)
        val s = l.snippets[0]
        assertEquals("ifmain", s.prefix)
        assertEquals("If main", s.name)
        assertEquals("if __name__ == \"__main__\":", s.body)
        assertEquals("guard", s.description)
        assertTrue(s.scope.isEmpty())
    }

    @Test fun bodyArrayJoinsWithNewlines() {
        val l = one("""{"f":{"prefix":"fn","body":["function ${'$'}{1:name}() {","\t${'$'}0","}"]}}""")
        assertEquals("function ${'$'}{1:name}() {\n\t${'$'}0\n}", l.snippets[0].body)
        val e = SnippetEngine.expand(l.snippets[0].body)
        assertEquals("function name() {\n    \n}", e.text)
        assertEquals(listOf(1, 0), e.tabStops.map { it.index })
    }

    @Test fun prefixArrayMakesOneSnippetPerPrefix() {
        val l = one("""{"f":{"prefix":["fn","func","lambda"],"body":"x"}}""")
        assertEquals(listOf("fn", "func", "lambda"), l.snippets.map { it.prefix })
        for (s in l.snippets) assertEquals("x", s.body)
    }

    @Test fun topLevelArrayForm() {
        val l = one("""[{"prefix":"a","body":"A","name":"first"},{"prefix":"b","body":"B"}]""")
        assertEquals(listOf("a", "b"), l.snippets.map { it.prefix })
        assertEquals("first", l.snippets[0].name)
        assertEquals("snippet 2", l.snippets[1].name)
    }

    @Test fun singleSnippetObjectForm() {
        val l = one("""{"prefix":"solo","body":"S"}""")
        assertEquals(1, l.snippets.size)
        assertEquals("solo", l.snippets[0].prefix)
        assertEquals("snippets", l.snippets[0].name)
    }

    @Test fun brokenJsonIsReportedNotThrown() {
        val l = one("{ this is not json ")
        assertEquals(0, l.snippets.size)
        assertEquals(1, l.skipped.size)
        assertTrue(l.skipped[0].reason.startsWith("invalid JSON"))
        assertFalse(l.ok)
    }

    @Test fun badEntriesAreSkippedAndTheRestKept() {
        val l = one(
            """{
              "noBody": {"prefix": "nb"},
              "noPrefix": {"body": "x"},
              "emptyPrefix": {"prefix": ["", "  "], "body": "x"},
              "badBody": {"prefix": "bb", "body": ["ok", 5]},
              "notObject": 7,
              "good": {"prefix": "ok", "body": "fine"}
            }"""
        )
        assertEquals(listOf("ok"), l.snippets.map { it.prefix })
        assertEquals(5, l.skipped.size)
        val reasons = l.skipped.associate { it.name to it.reason }
        assertEquals("no body", reasons["noBody"])
        assertEquals("no prefix", reasons["noPrefix"])
        assertEquals("no prefix", reasons["emptyPrefix"])
        assertEquals("body line 2 is not a string", reasons["badBody"])
        assertEquals("not a snippet object", reasons["notObject"])
    }

    @Test fun laterEntriesWinOnTheSamePrefix() {
        val l = one("""{"first":{"prefix":"x","body":"OLD"},"second":{"prefix":"x","body":"NEW"}}""")
        assertEquals(1, l.snippets.size)
        assertEquals("NEW", l.snippets[0].body)
    }

    @Test fun mergeLaterFileWins() {
        val a = one("""{"a":{"prefix":"x","body":"A"},"b":{"prefix":"y","body":"B"}}""")
        val b = one("""{"c":{"prefix":"x","body":"C"}}""")
        val m = UserSnippets.merge(listOf(a, b))
        assertEquals(setOf("x", "y"), m.snippets.map { it.prefix }.toSet())
        assertEquals("C", m.snippets.first { it.prefix == "x" }.body)
    }

    @Test fun scopeFiltersByLanguage() {
        val l = one(
            """{
              "py": {"prefix": "pyonly", "body": "P", "scope": "python"},
              "kt": {"prefix": "ktonly", "body": "K", "scope": ["kotlin"]},
              "multi": {"prefix": "multi", "body": "M", "scope": "python, javascript"},
              "all": {"prefix": "any", "body": "A"}
            }"""
        )
        assertEquals(setOf("pyonly", "multi", "any"), l.extraFor("py").map { it.prefix }.toSet())
        assertEquals(setOf("ktonly", "any"), l.extraFor("kt").map { it.prefix }.toSet())
        assertEquals(setOf("multi", "any"), l.extraFor("js").map { it.prefix }.toSet())
        assertEquals(setOf("any"), l.extraFor("go").map { it.prefix }.toSet())
    }

    @Test fun userSnippetsWinOverBuiltIns() {
        val l = one("""{"mine":{"prefix":"ifmain","body":"MINE"}}""")
        val r = SnippetEngine.expandAll("ifmain", 6, "python", extra = l.extraFor("python"))
        assertEquals("MINE", r!!.text)
        // and the built-in still answers when the user has no snippet for that prefix
        val built = SnippetEngine.expandAll("def", 3, "python", extra = l.extraFor("python"))
        assertTrue(built!!.text.startsWith("def name(args):"))
    }

    @Test fun unreadableOrMissingFileIsAnEmptyLoad() {
        val missing = UserSnippets.load(File("/nonexistent/snippets.json"))
        assertEquals(0, missing.snippets.size)
        assertTrue(missing.ok)
        val dir = File("/tmp")
        val notAFile = UserSnippets.load(dir)
        assertEquals(0, notAFile.snippets.size)
        assertEquals(0, UserSnippets.load(null).snippets.size)
    }

    @Test fun loadReadsAFileAndNamesItInErrors() {
        val f = File.createTempFile("snippets", ".json")
        try {
            f.writeText("""{"x":{"prefix":"px","body":"X"}}""")
            val l = UserSnippets.load(f)
            assertEquals(listOf("px"), l.snippets.map { it.prefix })
            f.writeText("nope")
            val bad = UserSnippets.load(f)
            assertEquals(0, bad.snippets.size)
            assertEquals(f.name, bad.skipped[0].name)
        } finally { f.delete() }
    }

    @Test fun oddButLegalContentSurvives() {
        val l = one("""{"u":{"prefix":"[un]","body":"line\twith\ttabs and ${'$'}1 and émoji 🚀"}}""")
        assertEquals("[un]", l.snippets[0].prefix)
        val e = SnippetEngine.expand(l.snippets[0].body)
        assertEquals("line    with    tabs and  and émoji 🚀", e.text)
        // $1 plus the implicit final stop
        assertEquals(listOf(1, 0), e.tabStops.map { it.index })
    }

    @Test fun neverThrowsOnRandomInput() {
        val rnd = Random(9)
        val alphabet = "{}[]\",:ab${'$'}1 \n\t\\0123456789".toCharArray()
        var parsed = 0
        repeat(2000) {
            val sb = StringBuilder()
            repeat(rnd.nextInt(60)) { sb.append(alphabet[rnd.nextInt(alphabet.size)]) }
            val l = UserSnippets.parse(sb.toString())
            parsed++
            // whatever came back is usable: every snippet has a prefix and a body
            for (s in l.snippets) {
                assertTrue(s.prefix.isNotBlank())
                assertTrue(s.body.isNotEmpty())
            }
        }
        assertEquals(2000, parsed)
    }

    @Test fun deeplyNestedJsonIsReported() {
        val deep = "[".repeat(20_000) + "]".repeat(20_000)
        val l = UserSnippets.parse(deep)
        assertEquals(0, l.snippets.size)
        assertEquals(1, l.skipped.size)
    }
}
