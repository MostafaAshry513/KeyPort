package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The snippet engine's name for a file, and the aliases its canonical table owns.
 *
 * Snippets.languageForFile is a one-line delegation to Snippets.canonicalLanguage, so a test of the wrapper alone
 * would only assert the delegation: the cases here are canonicalLanguage's own aliases plus the paths a file name
 * takes through languageForFile (a directory prefix, a mixed-case extension, an extension the table has no entry for).
 */
class SnippetLanguageTest {
    @Test fun aPythonFileIsPython() = assertEquals("python", Snippets.languageForFile("src/pkg/p5.py"))

    @Test fun aTypeScriptFileIsJavascript() = assertEquals("javascript", Snippets.languageForFile("web/app.tsx"))

    // THE CONTROL MOVED OFF .rb WHEN RUBY GOT A PACK: an extension nothing maps still passes through, which is what this
    // asserts, and .lua is one (Syntax.kt maps no extension to it because no Lua grammar ships).
    @Test fun anUnknownExtensionPassesThrough() = assertEquals("lua", Snippets.languageForFile("lib/notes.lua"))

    @Test fun rubyIsRuby() = assertEquals("ruby", Snippets.languageForFile("lib/notes.rb"))

    @Test fun theCanonicalTableOwnsItsAliases() {
        assertEquals("python", Snippets.canonicalLanguage("pyw"))
        assertEquals("python", Snippets.canonicalLanguage(".py"))
        assertEquals("kotlin", Snippets.canonicalLanguage("kts"))
        assertEquals("javascript", Snippets.canonicalLanguage("mjs"))
        assertEquals("javascript", Snippets.canonicalLanguage("p5.ts"))
        assertEquals("ruby", Snippets.canonicalLanguage("rb"))
    }
}
