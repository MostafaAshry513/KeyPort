package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/**
 * The snippet engine's name for a file, and the aliases its canonical table owns.
 *
 * languageForFile is NOT a delegation to canonicalLanguage any more: it asks the scope the editor coloured the file
 * with, because a second extension table disagreed with the first about every file recognised by NAME - a Gemfile and
 * a .bashrc were coloured and had an empty popup. canonicalLanguage carries no alias table any more: every caller in the
 * product hands it a name languageForScope already returned, and every one of those is canonical, so its forty extension
 * aliases were unreachable - jedi and tsserver call languageForFile with a path too, which is what the old comment here
 * got wrong. What it still owns is the normalising: lowercase, a leading dot stripped, the last dotted segment.
 */
class SnippetLanguageTest {
    @Test fun aPythonFileIsPython() = assertEquals("python", Snippets.languageForFile("src/pkg/p5.py"))

    @Test fun aTypeScriptFileIsJavascript() = assertEquals("javascript", Snippets.languageForFile("web/app.tsx"))

    // AN EXTENSION NOTHING MAPS HAS NO LANGUAGE, and the empty answer is the contract now. It used to pass the
    // extension through as if it were a language id - "notes.lua" answered "lua" - which read like an answer and was
    // the same silence as no pack at all, one layer earlier.
    //
    // THE FIXTURE IS DELIBERATELY AN EXTENSION NO LANGUAGE CLAIMS. That is what this line is about: the unmapped case,
    // not .bak, and not whichever file it names. It was .lua until lua got a grammar and a pack - at which point the
    // file WAS mapped and this went red, correctly and about the fixture rather than about the code. .bak is chosen
    // from the tables rather than by eye: no extToScope entry, no CONFIG_BY_EXT entry, no ConfigNames name, no
    // LANGUAGE_BY_SCOPE line, and no vendored grammar declares it, so nothing claims it today. The premise is asserted
    // below rather than left in a comment, so the next language that claims it produces a sentence saying what to do
    // instead of a red that reads like a regression.
    @Test fun anUnmappedExtensionHasNoLanguage() {
        assertFalse("'bak' is a mapped extension now, so this fixture no longer tests the unmapped case - pick an "
                + "extension no table claims", "bak" in Syntax.extensions())
        assertEquals("", Snippets.languageForFile("lib/notes.bak"))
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

}
