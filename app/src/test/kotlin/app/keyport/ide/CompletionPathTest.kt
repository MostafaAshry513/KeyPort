package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Which languages take the scoped, keyword-aware completion path - walked over every scope the editor can open.
 *
 * THE DEFECT THIS HOLDS SHUT. Syntax.language wrapped SnippetLanguage only when the file's language had a snippet pack,
 * a condition written when the pack was all SnippetLanguage published. ScopedWords and KeywordTable came later and are
 * not packs, so a rule could exist for a language and never run: css, less, scss, groovy and php each had a scope rule
 * and never reached it, and a .php or .groovy file kept the whole-buffer list.
 *
 * A rule that exists and does not run is invisible to every test that only asks "does the rule work", which is why the
 * guard is this walk and not another case on ScopedWords: it asks the question of every scope the editor can produce,
 * and it fails in both directions - a scope that should be wrapped and is not, and a scope that is wrapped and should
 * not be. The second direction is what keeps the fix from being wider than the defect.
 */
class CompletionPathTest {

    private fun reachable(): Set<String> = Syntax.scopes() + ConfigNames.scopes()

    /**
     * The scopes that never reach SnippetLanguage at all, named rather than derived, so a new language has to be
     * classified here instead of landing in whichever bucket the condition happens to put it in.
     */
    private val neverWrapped = setOf(
        "source.python",      // PythonLanguage, before this is consulted: jedi owns its publishing
        // MAKEFILE WAS HERE AND LEFT BY GAINING A TABLE, not by a test edit - the same way ruby left by gaining a rule.
        // It still has no snippet pack (SnippetEngineTest names it as one of the three), but a Makefile's directives are
        // now a keyword table, so CompletionPath.wraps is true and its word list is scoped instead of being the whole
        // buffer. Leaving it here would have pinned a behaviour the tree stopped having, which is exactly the assertion
        // that teaches people to edit this list without looking.
        //
        // DOCKERFILE WAS NEVER ON THIS LIST, and the evidence is not the list: it has had a snippet pack since the pack
        // index was written (SnippetEngine's dockerfile pack, reachable through Snippets.languageForScope), so it has
        // reached SnippetLanguage all along and its new keyword table changes the word list, not the wrap.
        "text.html.markdown", // ditto
        // THE SIX THAT BECAME REACHABLE HAVE NO PACK, NO SCOPE RULE AND NO KEYWORD TABLE, so nothing for
        // SnippetLanguage to publish and the whole-buffer list is the right answer for them - the same three reasons
        // this list exists to record. A .cs file's popup is the words in the file, which is what it was before the
        // grammar was reachable, and now at least the file is coloured.
        "source.diff", "source.dart", "source.powershell", "source.cs", "source.swift", "text.tex.latex",
        // AN IGNORE FILE IS A LANGUAGE WITH ONE RULE. It arrived in the tree with its own grammar, its name rules in
        // ConfigNames and a line in the pack index - and no pack, no scope rule and no keyword table, so there is
        // nothing for SnippetLanguage to publish and the whole-buffer list is the right answer for it. It is NAMED
        // here because it was unwrapped and unrecorded, which is the state this list exists to prevent: the tree
        // classified it, and this walk had no idea.
        "source.ignore",
    )

    /**
     * THE LANGUAGES THAT MUST KEEP THE WHOLE BUFFER, and they are a different list from [neverWrapped] on purpose: html
     * and xml do reach SnippetLanguage (they have snippet packs), and what must not change is their word LIST - neither
     * has a scope rule, so each still gets every word in the file. Measuring the wrap instead of the list would have
     * called this change safe for the wrong reason.
     *
     * RUBY WAS THE FOURTH AND LEFT THIS LIST BY GAINING A RULE, not by a test edit. The heredoc and percent-literal work
     * gave source.ruby a scope rule of its own, so a .rb file no longer keeps the whole buffer, and asserting that it
     * does would pin a behaviour the tree stopped having - the exact kind of assertion that teaches people to edit the
     * list without looking. The rule is pinned instead, in the test below, so it cannot be dropped in silence.
     */
    private val unchangedWholeBuffer = setOf(
        "text.html.basic", "text.xml", "text.html.markdown",
    )

    @Test fun everyScopeWithARuleOrATableIsWrapped() {
        val shouldWrap = ScopedWords.rules() + KeywordTable.scopes() + "source.dockerfile" + "source.sql" +
            "source.toml" + "source.json" + "source.json.comments" + "source.ts" + "source.tsx" + "source.js.jsx"
        val missed = shouldWrap.filter { !CompletionPath.wraps(it) }.sorted()
        assertEquals("scopes with a rule, a table or a pack that never reach it", emptyList<String>(), missed)
    }

    @Test fun everyScopeTheEditorCanOpenIsClassified() {
        assertEquals("the scopes that never reach SnippetLanguage", neverWrapped, reachable().filter { !CompletionPath.wraps(it) }.toSet())
    }

    /** The constraint the change was made under, measured on the list rather than on the wrap. */
    @Test fun theLanguagesWithNoScopeRuleStillKeepTheWholeBuffer() {
        val text = "class A {\n    int field;\n    void one() {\n        int alpha = 0;\n    }\n}"
        for (scope in unchangedWholeBuffer) {
            assertFalse("$scope must have no scope rule", ScopedWords.handles(scope))
            assertEquals("$scope must keep every word in the buffer",
                ScopedWords.words(text).distinct(), ScopedWords.inScope(text, 3, 8, scope))
        }
        // THE ONE THAT LEFT, pinned so the reason it left stays true: ruby has a rule now, and if the rule ever goes
        // the buffer it falls back to is the defect the rule was written for, not a simplification.
        assertTrue("source.ruby has a scope rule, which is why it is not one of the whole-buffer languages",
            ScopedWords.handles("source.ruby"))
    }

    @Test fun aRuleForAScopeNoFileCanOpenIsDead() {
        val dead = (ScopedWords.rules() + KeywordTable.scopes()).filter { it !in reachable() }.sorted()
        assertEquals("rules and tables for scopes the editor cannot produce", emptyList<String>(), dead)
    }

    /**
     * THE ENUMERATION IS WHAT MAKES A TABLE REACHABLE. source.ts and source.tsx are in Syntax.scopes(), which is why
     * the TypeScript keyword table is covered by the walk above for free - the table was added to KeywordTable.scopes()
     * and this test's first case then required it to be wrapped and reachable. If either extension ever leaves the
     * table, that assertion fails here rather than the table going quietly unread.
     */
    @Test fun theTypeScriptScopesAreInTheEnumeration() {
        assertTrue("source.ts must be a scope the editor can produce", "source.ts" in reachable())
        assertTrue("source.tsx must be a scope the editor can produce", "source.tsx" in reachable())
        assertTrue("and both must be wrapped", CompletionPath.wraps("source.ts") && CompletionPath.wraps("source.tsx"))
        assertTrue("a table for a scope in this enumeration is what makes it reachable",
            KeywordTable.scopes().containsAll(setOf("source.ts", "source.tsx")))
    }

    @Test fun pythonIsItsOwnPathAndNullIsNoPath() {
        assertFalse(CompletionPath.wraps("source.python"))
        assertFalse(CompletionPath.wraps(null))
        assertTrue(CompletionPath.wraps("source.php"))
        assertTrue(CompletionPath.wraps("source.groovy"))
        assertTrue(CompletionPath.wraps("source.css.scss"))
        assertTrue(CompletionPath.wraps("source.css"))
        assertTrue(CompletionPath.wraps("source.css.less"))
    }
}
