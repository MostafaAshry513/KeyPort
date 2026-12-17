package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Snippets.languageForFile: a file name in, the language the snippet engine works in, out.
 *
 * WHY THIS EXISTS. converter_tests.py carried this converter as a declared gap that expired on 2026-12-15, and the gate
 * redded on the date: "re-argue it with a new date or close it". Its own reason for the gap said the answer was simply not
 * written - "a one-line delegation to canonicalLanguage, and canonicalLanguage is where the contract lives" - so this
 * closes it with that contract's cases plus the paths only the wrapper can get wrong: a directory before the name, a name
 * with no extension, an upper-case extension, and a leading dot.
 *
 * The wrapper is one line, and that is exactly why the cases are worth pinning: substringAfterLast('/') is the only thing
 * it adds, and a name like "dir.py/README" is the shape that would pass a naive test while losing the file's real
 * extension. Every case below is a pure string mapping: no device, no build, no emulator.
 */
class SnippetLanguageTest {

    // THE CONTRACT canonicalLanguage OWNS, asserted through the wrapper so the delegation is covered too.
    @Test fun pythonSpellingsAllReachPython() {
        assertEquals("python", SnippetEngine.languageForFile("flow.py"))
        assertEquals("python", SnippetEngine.languageForFile("flow.pyw"))
        assertEquals("python", SnippetEngine.languageForFile("script.python"))
    }

    @Test fun kotlinSpellingsAllReachKotlin() {
        assertEquals("kotlin", SnippetEngine.languageForFile("Main.kt"))
        assertEquals("kotlin", SnippetEngine.languageForFile("build.gradle.kts"))
        assertEquals("kotlin", SnippetEngine.languageForFile("Thing.kotlin"))
    }

    @Test fun everyJavascriptSpellingReachesJavascript() {
        for (name in listOf("a.js", "a.jsx", "a.mjs", "a.cjs", "a.javascript", "a.ts", "a.tsx", "a.typescript")) {
            assertEquals("javascript for $name", "javascript", SnippetEngine.languageForFile(name))
        }
    }

    // WHAT THE WRAPPER ADDS: everything before the last slash is dropped, so a path is answered by its file name alone.
    @Test fun aDirectoryIsDroppedAndTheFileNameAnswers() {
        assertEquals("python", SnippetEngine.languageForFile("/sdcard/proj/flow.py"))
        assertEquals("python", SnippetEngine.languageForFile("a/b/c/flow.py"))
    }

    // THE CASE A NAIVE TEST MISSES: the last path segment is what counts, not the last dot in the whole string.
    @Test fun theLastSegmentDecidesNotTheFirstDot() {
        assertEquals("readme", SnippetEngine.languageForFile("notes.py/README"))
        assertEquals("python", SnippetEngine.languageForFile("notes.md/flow.py"))
    }

    // AN UNKNOWN EXTENSION IS ANSWERED AS ITSELF rather than guessed into a language, and the case is pinned because a
    // fallback that invented one would silently give a wrong snippet set rather than none.
    @Test fun anUnknownExtensionIsAnsweredAsItself() {
        assertEquals("md", SnippetEngine.languageForFile("README.md"))
        assertEquals("zzz", SnippetEngine.languageForFile("thing.zzz"))
    }

    // A NAME WITH NO EXTENSION HAS NO LANGUAGE, and it answers the whole name lower-cased rather than crashing or empty.
    @Test fun aNameWithNoExtensionAnswersItsOwnName() {
        assertEquals("makefile", SnippetEngine.languageForFile("Makefile"))
        assertEquals("readme", SnippetEngine.languageForFile("README"))
    }

    // UPPER CASE AND A LEADING DOT BOTH REACH THE SAME ANSWER as their lower-case spelling: canonicalLanguage trims the
    // dot and lower-cases, and a test that only used lower-case names would not notice if either stopped happening.
    @Test fun caseAndLeadingDotDoNotChangeTheAnswer() {
        assertEquals("python", SnippetEngine.languageForFile("FLOW.PY"))
        assertEquals("python", SnippetEngine.languageForFile("flow..py"))
        assertEquals("kotlin", SnippetEngine.languageForFile("Main.KT"))
    }
}
