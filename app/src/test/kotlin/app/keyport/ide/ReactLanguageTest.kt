package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A .tsx or .jsx file first opened as plain text - nothing mapped the two React extensions - and then, when the mapping
 * was added, took the base TypeScript and JavaScript grammars because the two React grammars were not in the tree. That
 * was a coloured file with its tags only partly scoped: the script half right, the JSX wrong.
 *
 * Both grammars are vendored now and each extension resolves to its own scope. JAVASCRIPT REACT DECLARES source.js.jsx,
 * not source.jsx - that is vscode's own name for it, and a mapping to the tidier spelling would name a scope no grammar
 * declares, which opens as plain text while the test that only checked the string would still pass.
 */
class ReactLanguageTest {
    @Test fun reactTypeScriptGetsTheReactGrammar() {
        assertEquals("source.tsx", Syntax.scopeFor("App.tsx"))
        assertEquals("source.tsx", Syntax.scopeFor("components/Button.tsx"))
        assertEquals("source.tsx", Syntax.scopeFor("UPPER.TSX"))
    }

    @Test fun reactJavaScriptGetsItsOwnScopeNameNotTheTidyOne() {
        assertEquals("source.js.jsx", Syntax.scopeFor("App.jsx"))
        assertEquals("source.js.jsx", Syntax.scopeFor("src/pages/Home.jsx"))
    }

    @Test fun theBaseExtensionsAreUnchanged() {
        assertEquals("source.ts", Syntax.scopeFor("a.ts"))
        assertEquals("source.ts", Syntax.scopeFor("a.mts"))
        assertEquals("source.js", Syntax.scopeFor("a.js"))
        // CJS AND MJS ARE JAVASCRIPT, here and in vscode's own table: the JavaScript grammar's scope is source.js and
        // it is the grammar those files open with. No grammar in the tree declares source.cjs, so a mapping to it
        // would open the file as plain text while an assertion about the string still passed.
        assertEquals("source.js", Syntax.scopeFor("a.cjs"))
    }

    @Test fun anUnknownExtensionStillResolvesToNothing() {
        assertNull(Syntax.scopeFor("notes.txt"))
        // A MAKEFILE WAS THE SECOND CASE HERE and it is not an unknown name any more: it is a language by its name now
        // (source.makefile, answered in ConfigNames), which is what that commit was for. Asserting null on it here would
        // make this test demand that the app forget something it learned.
    }

    @Test fun theStatusLineNamesTheReactLanguage() {
        assertEquals("TypeScript React", Syntax.languageName(Syntax.scopeFor("App.tsx")))
        assertEquals("JavaScript React", Syntax.languageName(Syntax.scopeFor("App.jsx")))
    }

    @Test fun aComponentIsStillLineCommentedWithSlashes() {
        // the chord reads the same table the base languages do, so a scope that is new there must answer too
        assertEquals("// ", CommentSyntax.linePrefix(Syntax.scopeFor("App.tsx")))
        assertEquals("// ", CommentSyntax.linePrefix(Syntax.scopeFor("App.jsx")))
    }
}
