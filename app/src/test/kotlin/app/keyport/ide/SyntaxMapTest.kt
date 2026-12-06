package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/**
 * What a file name is highlighted as. The mapping breaks quietly - an extension that resolves to nothing opens
 * as plain text and looks like a colourless theme, a wrong entry highlights a file with the wrong grammar - so
 * the acceptance list is asserted one language at a time, from a file name to the name the UI shows.
 */
class SyntaxMapTest {

    private fun name(file: String) = SyntaxMap.languageName(SyntaxMap.scopeFor(file))

    @Test fun theTenAcceptanceLanguagesAreColoured() {
        // ROADMAP F02: Python, Kotlin, Java, JS, JSON, XML, HTML, CSS, Markdown, Shell are coloured
        assertEquals("Python", name("a.py"))
        assertEquals("Kotlin", name("a.kt"))
        assertEquals("Java", name("a.java"))
        assertEquals("JavaScript", name("a.js"))
        assertEquals("JSON", name("a.json"))
        assertEquals("XML", name("a.xml"))
        assertEquals("HTML", name("a.html"))
        assertEquals("CSS", name("a.css"))
        assertEquals("Markdown", name("a.md"))
        assertEquals("Shell", name("a.sh"))
    }

    @Test fun theExtensionsEachLanguageIsWrittenWithResolve() {
        assertEquals("source.kotlin", SyntaxMap.scopeFor("build.gradle.kts"))
        assertEquals("source.python", SyntaxMap.scopeFor("setup.pyw"))
        assertEquals("source.js", SyntaxMap.scopeFor("index.mjs"))
        assertEquals("source.ts", SyntaxMap.scopeFor("a.mts"))
        assertEquals("source.cpp", SyntaxMap.scopeFor("main.cc"))
        assertEquals("source.yaml", SyntaxMap.scopeFor("ci.yml"))
        assertEquals("source.shell", SyntaxMap.scopeFor("x.zsh"))
    }

    @Test fun theNamesWithoutAnExtensionResolve() {
        assertEquals("Dockerfile", name("Dockerfile"))
        assertEquals("Dockerfile", name("Containerfile"))
        assertEquals("Dockerfile", name("Dockerfile.dev"))
        assertEquals("TOML", name("Cargo.lock"))
        assertEquals("TOML", name("Pipfile"))
    }

    @Test fun caseDoesNotMatterForTheNamesWithoutAnExtensionEither() {
        assertEquals("source.python", SyntaxMap.scopeFor("A.PY"))
        // the extension was lowercased while the names without one were matched exactly, so a file typed as
        // "dockerfile" opened as plain text next to a "Dockerfile" that was highlighted
        assertEquals("Dockerfile", name("dockerfile"))
        assertEquals("Dockerfile", name("dockerfile.dev"))
        assertEquals("TOML", name("pipfile"))
    }

    @Test fun aFileWithNoExtensionIsPlainText() {
        assertNull(SyntaxMap.scopeFor("NOTES"))
        assertEquals("Plain text", name("NOTES"))
    }

    @Test fun anUnknownExtensionIsPlainTextAndNotAGuess() {
        assertNull(SyntaxMap.scopeFor("a.zzz"))
        assertEquals("Plain text", name("a.zzz"))
    }

    @Test fun theDiagnosticsLanguageIdComesFromTheSameTable() {
        assertEquals("rs", SyntaxMap.langIdFor("source.rust"))
        assertEquals("py", SyntaxMap.langIdFor("source.python"))
        assertEquals("py", SyntaxMap.langIdFor("py"))
        assertEquals("PY", SyntaxMap.langIdFor("PY")?.uppercase())
        assertNull(SyntaxMap.langIdFor(null))
        assertNull(SyntaxMap.langIdFor("   "))
    }

    @Test fun everyScopeTheMapProducesHasAName() {
        val unnamed = SyntaxMap.extToScope.values.toSet().filter { SyntaxMap.languageName(it) == "Plain text" }
        assertEquals(emptySet<String>(), unnamed.toSet())
    }
}
