package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The table itself. Two assertions per language on purpose: what its comment token must be, and what it must never
 * be. The second kind is the one that catches a fallback like "// for everything else", which is what made HTML, XML,
 * CSS and Markdown claim a line comment they do not have.
 */
class LanguagesTest {
    private fun spec(scope: String) = Languages.forScope(scope) ?: error("no spec for $scope")

    @Test fun everyScopeAndExtensionIsClaimedOnce() {
        assertEquals("duplicate scope", Languages.all.size, Languages.all.map { it.scope }.toSet().size)
        val exts = Languages.all.flatMap { it.extensions }
        assertEquals("an extension is claimed by two languages: ${exts.groupBy { it }.filter { it.value.size > 1 }}",
            exts.size, exts.toSet().size)
        val names = Languages.all.flatMap { it.names.map { n -> n.lowercase() } }
        assertEquals("a file name is claimed by two languages", names.size, names.toSet().size)
    }

    @Test fun hashCommentLanguagesAreHashAndNeverSlashSlash() {
        for (s in listOf("source.python", "source.shell", "source.yaml", "source.toml", "source.dockerfile")) {
            assertEquals(s, "#", spec(s).lineComment)
            assertNotEquals(s, "//", spec(s).lineComment)
        }
    }

    @Test fun slashCommentLanguagesAreSlashSlashAndNeverHash() {
        for (s in listOf("source.kotlin", "source.java", "source.js", "source.ts", "source.c", "source.cpp",
            "source.go", "source.rust")) {
            assertEquals(s, "//", spec(s).lineComment)
            assertNotEquals(s, "#", spec(s).lineComment)
        }
    }

    @Test fun sqlIsDoubleDashAndNothingElse() {
        assertEquals("--", spec("source.sql").lineComment)
    }

    /** The four languages the old snippet table gave "//", plus json: none of them has a line comment at all. */
    @Test fun languagesWithNoLineCommentHaveNoneAndNeverSlashSlash() {
        for (s in listOf("text.html.basic", "source.css", "text.xml", "text.html.markdown", "source.json")) {
            assertEquals(s, "", spec(s).lineComment)
            assertNotEquals(s, "//", spec(s).lineComment)
        }
    }

    @Test fun htmlXmlAndMarkdownHaveAnHtmlBlockComment() {
        for (s in listOf("text.html.basic", "text.xml", "text.html.markdown")) {
            assertEquals(s, "<!--" to "-->", spec(s).blockComment)
        }
    }

    @Test fun typescriptKeepsItsOwnLspIdButSharesJavascriptTheRestOfTheWay() {
        assertEquals("typescript", spec("source.ts").lspId)
        assertEquals("javascript", spec("source.ts").id)
        assertEquals("javascript", spec("source.js").lspId)
    }

    @Test fun filesResolveByNameThenExtension() {
        assertEquals("source.dockerfile", Languages.scopeFor("Dockerfile"))
        assertEquals("source.dockerfile", Languages.scopeFor("Containerfile"))
        assertEquals("source.dockerfile", Languages.scopeFor("/a/b/Dockerfile"))
        assertEquals("source.toml", Languages.scopeFor("Cargo.lock"))
        assertEquals("source.python", Languages.scopeFor("A.PY"))
        assertEquals("source.ts", Languages.scopeFor("x.tsx"))
    }

    /** No grammar ships for these, so the app must not pretend to know how to comment them. */
    @Test fun unsupportedLanguagesResolveToNothing() {
        for (n in listOf("a.rb", "a.lua", "a.cs", "a.swift", "a.php", "a.scala", "a.dart", "a.unknown")) {
            assertNull("$n must not resolve to a language", Languages.forFile(n))
        }
    }

    /** Every language has a name for the status bar, and it is never the raw scope. */
    @Test fun everyLanguageHasADisplayName() {
        for (l in Languages.all) {
            assertTrue("${l.scope} has no display name", l.display.isNotEmpty())
            assertNotEquals("${l.scope} shows its scope in the status bar", l.scope, l.display)
        }
    }

    /** A language the table does not know says so, and names the extension; it never passes for a loaded grammar. */
    @Test fun anUnknownLanguageSaysSoInTheStatusBar() {
        assertEquals("Plain text, no grammar for .rb", Languages.statusName(null, "notes.rb"))
        assertEquals("Plain text", Languages.statusName(null, "Makefile"))
        assertEquals("Plain text", Languages.statusName(null, null))
        assertEquals("Go", Languages.statusName("source.go", "main.go"))
        assertEquals("Python", Languages.statusName("source.python", "script.txt"))
    }

    @Test fun everyScopeHasAGrammarEntry() {
        val scopes = Languages.all.map { it.scope }
        assertTrue("table is empty", scopes.isNotEmpty())
        assertEquals(19, scopes.size)
    }
}
