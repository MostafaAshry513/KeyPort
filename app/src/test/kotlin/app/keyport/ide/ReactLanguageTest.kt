package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A .tsx or .jsx file used to open as plain text: the TypeScript and JavaScript grammars shipped, but nothing mapped
 * the two React extensions, so Syntax.scopeFor answered null and the editor had no language at all. The row that caught
 * it is a user opening a React component and seeing a grey file.
 *
 * These pin the mapping and the two neighbours it must not disturb: the base extensions still resolve to the same
 * scopes, and an extension nobody claims still resolves to nothing rather than to the nearest guess.
 */
class ReactLanguageTest {
    @Test fun reactTypeScriptGetsTheTypeScriptGrammar() {
        assertEquals("source.ts", Syntax.scopeFor("App.tsx"))
        assertEquals("source.ts", Syntax.scopeFor("components/Button.tsx"))
        assertEquals("source.ts", Syntax.scopeFor("UPPER.TSX"))
    }

    @Test fun reactJavaScriptGetsTheJavaScriptGrammar() {
        assertEquals("source.js", Syntax.scopeFor("App.jsx"))
        assertEquals("source.js", Syntax.scopeFor("src/pages/Home.jsx"))
    }

    @Test fun theBaseExtensionsAreUnchanged() {
        assertEquals("source.ts", Syntax.scopeFor("a.ts"))
        assertEquals("source.ts", Syntax.scopeFor("a.mts"))
        assertEquals("source.js", Syntax.scopeFor("a.js"))
        assertEquals("source.js", Syntax.scopeFor("a.cjs"))
    }

    @Test fun anUnknownExtensionStillResolvesToNothing() {
        assertNull(Syntax.scopeFor("notes.txt"))
        assertNull(Syntax.scopeFor("Makefile"))
    }

    @Test fun theStatusLineNamesTheBaseLanguage() {
        assertEquals("TypeScript", Syntax.languageName(Syntax.scopeFor("App.tsx")))
        assertEquals("JavaScript", Syntax.languageName(Syntax.scopeFor("App.jsx")))
    }
}
