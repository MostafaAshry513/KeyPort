package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The snippet engine's name for a file, and the aliases its canonical table owns.
 *
 * languageForFile is NOT a delegation to canonicalLanguage any more: it asks the scope the editor coloured the file
 * with, because a second extension table disagreed with the first about every file recognised by NAME - a Gemfile and
 * a .bashrc were coloured and had an empty popup. canonicalLanguage still owns the bare ids its callers pass (jedi says
 * "python", tsserver says "typescript"), which is what the alias cases below are about.
 */
class SnippetLanguageTest {
    @Test fun aPythonFileIsPython() = assertEquals("python", Snippets.languageForFile("src/pkg/p5.py"))

    @Test fun aTypeScriptFileIsJavascript() = assertEquals("javascript", Snippets.languageForFile("web/app.tsx"))

    // AN EXTENSION NOTHING MAPS HAS NO LANGUAGE, and the empty answer is the contract now. It used to pass the
    // extension through as if it were a language id - "notes.lua" answered "lua" - which read like an answer and was
    // the same silence as no pack at all, one layer earlier. .lua is still the subject: Syntax.kt maps no extension to
    // it because no Lua grammar ships, so the file is coloured by nothing and the popup is empty, which is true.
    @Test fun anUnmappedExtensionHasNoLanguage() {
        assertEquals("", Snippets.languageForFile("lib/notes.lua"))
        assertEquals("", Snippets.languageForFile("notes.zzz"))
        // the bare id is still an id: a caller that knows the language asks for it, and canonicalLanguage answers it
        assertEquals("lua", Snippets.canonicalLanguage("lua"))
    }

    @Test fun rubyIsRuby() = assertEquals("ruby", Snippets.languageForFile("lib/notes.rb"))

    // THE CLASS, NOT ONE EXAMPLE. An extension that spells a language is still an extension nothing maps: the
    // pass-through answered a pack for every one of these, and a file named notes.python was never coloured by the
    // editor, so the popup was the only thing working in it. Named here so that restoring the pass-through reds on the
    // class rather than on .lua alone, which reads like a single quirk.
    @Test fun anExtensionThatSpellsALanguageIsStillNotALanguage() {
        for (ext in listOf("python", "ruby", "typescript", "kotlin", "javascript", "rust", "shell"))
            assertEquals("notes.$ext has no grammar, so it has no pack", "", Snippets.languageForFile("notes.$ext"))
    }

    @Test fun theCanonicalTableOwnsItsAliases() {
        assertEquals("python", Snippets.canonicalLanguage("pyw"))
        assertEquals("python", Snippets.canonicalLanguage(".py"))
        assertEquals("kotlin", Snippets.canonicalLanguage("kts"))
        assertEquals("javascript", Snippets.canonicalLanguage("mjs"))
        assertEquals("javascript", Snippets.canonicalLanguage("p5.ts"))
        assertEquals("ruby", Snippets.canonicalLanguage("rb"))
    }
}
