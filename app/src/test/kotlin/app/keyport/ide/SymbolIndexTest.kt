package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/** Reading definitions out of a file, before any project or device is involved. */
class SymbolIndexTest {
    private fun names(lang: String, text: String) = SymbolIndex.scan(lang, text).map { it.name }

    @Test fun pythonClassAndMethods() {
        val t = "class Greeter:\n    def welcome(self):\n        return 1\n\ndef main():\n    pass\n"
        assertEquals(listOf("Greeter", "welcome", "main"), names("Python", t))
    }

    @Test fun pythonAsyncDefCounts() {
        assertEquals(listOf("fetch"), names("Python", "async def fetch(url):\n    return url\n"))
    }

    @Test fun kotlinModifiersDoNotHideTheName() {
        val t = "private data class Doc(val name: String)\n\ninternal suspend fun loadAll(): List<Doc> = emptyList()\n"
        assertEquals(listOf("Doc", "loadAll"), names("Kotlin", t))
    }

    @Test fun goMethodsAndTypes() {
        val t = "func (s *Server) Serve(addr string) {\n}\n\ntype Server struct {\n}\n"
        assertEquals(listOf("Serve", "Server"), names("Go", t))
    }

    @Test fun rustVisibilityAndTypes() {
        val t = "pub async fn run() {\n}\n\npub struct Config {\n}\n"
        assertEquals(listOf("run", "Config"), names("Rust", t))
    }

    @Test fun shellFunctions() {
        assertEquals(listOf("build_all"), names("Shell", "build_all() {\n  echo hi\n}\n"))
    }

    @Test fun markdownHeadingsAreSymbols() {
        assertEquals(listOf("Intro", "Deep Dive"), names("Markdown", "# Intro\n\ntext\n\n## Deep Dive\n"))
    }

    @Test fun oneSymbolPerLineAtMost() {
        // A Kotlin line that is both a class declaration and a constructor is one symbol, not two.
        val hits = SymbolIndex.scan("Kotlin", "class Box(val x: Int)\n")
        assertEquals(1, hits.size)
        assertEquals("Box", hits[0].name)
    }

    @Test fun lineNumbersAreZeroBasedAndInFileOrder() {
        val hits = SymbolIndex.scan("Python", "x = 1\n\ndef a():\n    pass\n\nclass B:\n    pass\n")
        assertEquals(listOf(2, 5), hits.map { it.line })
    }

    @Test fun aCallInsideABodyIsNotADefinition() {
        val t = "def outer():\n    inner()\n"
        assertEquals(listOf("outer"), names("Python", t))
    }

    @Test fun aLanguageWithNoPatternsYieldsNothing() {
        assertTrue(SymbolIndex.scan("JSON", "{\"a\": 1}\n").isEmpty())
        assertTrue(SymbolIndex.scan("Plain text", "def notreally():\n").isEmpty())
    }
}
