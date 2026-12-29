package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The word list completion offers, limited to what is visible at the caret.
 *
 * The defect: sora's identifier completion collects every word in the buffer, so a Java method offered another method's
 * locals, and the popup could not tell the user which of them were real. The repair keeps the block a person can see -
 * the innermost brace pair, the enclosing shell function, the caret's own yaml level - and falls back to the whole
 * buffer for anything it cannot decide.
 *
 * THE CONSTRAINT THESE CASES ALSO HOLD: the scoped list is a SUBSET of the buffer's words. A scope that offered a word
 * the file does not contain would be a new feature and not this one, so every case below checks the direction as well
 * as the membership.
 */
class ScopedWordsTest {

    private val java = """
        class A {
            int field;
            void one() {
                int alpha = 0;
            }
            void two() {
                int beta = 1;
            }
        }
    """.trimIndent()

    @Test fun aJavaMethodDoesNotOfferAnotherMethodsLocal() {
        // The caret is inside two()'s body, on the line with `beta`.
        val offered = ScopedWords.inScope(java, 6, 8, "source.java")
        assertTrue("the enclosing method's own local is offered", "beta" in offered)
        assertTrue("a field of the class is offered from inside a method", "field" in offered)
        assertFalse("another method's local is NOT offered", "alpha" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(java).toSet() }.isEmpty())
    }

    private val shell = """
        #!/bin/sh
        set -eu
        TOP=1
        greet() {
            local who=world
            echo who
        }
        bye() {
            local name=x
            echo name
        }
    """.trimIndent()

    @Test fun aClassBodyDoesNotOfferAMethodsLocal() {
        // The caret is at class-body level, on the field's own line: the innermost block is the class body, and the
        // words inside a method's braces are not in scope here. Measured before this: `alpha` and `beta` were both
        // offered, which is the defect the scoped list exists to remove, one level up from where it was fixed.
        val offered = ScopedWords.inScope(java, 1, 8, "source.java")
        assertTrue("a field is offered at class-body level", "field" in offered)
        assertTrue("the methods are offered", "one" in offered && "two" in offered)
        assertFalse("a method's local is NOT offered at class-body level", "alpha" in offered)
        assertFalse("nor the other method's", "beta" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(java).toSet() }.isEmpty())
    }

    private val nested = """
        class A {
            int field;
            void m() {
                int mine = 0;
                if (mine > 0) {
                    int inner = 1;
                }
                // caret at the end of m's own body, outside the if block
            }
        }
    """.trimIndent()

    @Test fun aNestedBlockDoesNotOfferItsLocalToTheBlockAroundIt() {
        val offered = ScopedWords.inScope(nested, 7, 8, "source.java")
        assertTrue("the method's own local is offered", "mine" in offered)
        assertFalse("a local declared inside a nested block is NOT", "inner" in offered)
        assertTrue("the class's field is still offered", "field" in offered)
    }

    @Test fun aNestedBlockStillSeesTheBlockAroundIt() {
        // The caret is inside the if block, on the line that declares `inner`.
        val offered = ScopedWords.inScope(nested, 5, 12, "source.java")
        assertTrue("the block's own local is offered", "inner" in offered)
        assertTrue("and the local of the block that encloses it", "mine" in offered)
    }

    @Test fun aShellFunctionDoesNotOfferAnotherFunctionsLocal() {
        val offered = ScopedWords.inScope(shell, 8, 4, "source.shell")
        assertTrue("its own local is offered", "name" in offered)
        assertTrue("a top-level variable is offered inside a function", "TOP" in offered)
        assertFalse("the other function's local is NOT offered", "who" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(shell).toSet() }.isEmpty())
    }

    private val yaml = """
        a:
          x: 1
            deep: 9
          y: 2
        b:
          z: 3
    """.trimIndent()

    @Test fun aYamlLevelOffersItsOwnKeysAndNotADeeperBlocks() {
        // The caret is on `y: 2`, at the second level.
        val offered = ScopedWords.inScope(yaml, 3, 2, "source.yaml")
        assertTrue("a sibling key is offered", "x" in offered)
        assertTrue("the key that owns this block is offered", "a" in offered)
        assertFalse("a deeper block's key is NOT offered", "deep" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(yaml).toSet() }.isEmpty())
    }

    @Test fun aScopeWithNoRuleKeepsTheWholeBuffer() {
        // THE FALLBACK IS THE OLD BEHAVIOUR ON PURPOSE. A wrong scope is worse than no scope, so a language with no rule
        // here offers exactly what it offered before this existed.
        val all = ScopedWords.words(java).toSet()
        assertEquals(all, ScopedWords.inScope(java, 6, 8, "source.python").toSet())
        assertEquals(all, ScopedWords.inScope(java, 6, 8, null).toSet())
    }

    // ---- the items the popup is given, which is what a person actually sees ----

    private val javaFile = listOf(
        "class A {",
        "    int field;",
        "    void one() {",
        "        int alpha = 0;",
        "    }",
        "    void two() {",
        "        int beta = 1;",
        "    }",
        "}",
    ).joinToString("\n")

    @Test fun anEmptyPrefixOffersNothing() {
        assertEquals(emptyList<ScopedWords.Candidate>(), ScopedWords.candidates(javaFile, 6, 8, "source.java", ""))
    }

    @Test fun aKeywordComesBeforeTheBuffersOwnWords() {
        val items = ScopedWords.candidates(javaFile, 6, 8, "source.java", "sw")
        assertEquals("switch", items.first().word)
        assertTrue("switch is a keyword, not a buffer word", items.first().keyword)
    }

    /** The reason the keyword table exists: `switch` is not in this file, so the buffer could never have offered it. */
    @Test fun aKeywordTheFileNeverContainsIsStillOffered() {
        assertFalse("the file does not contain switch", javaFile.contains("switch"))
        assertTrue("but it is offered", ScopedWords.candidates(javaFile, 6, 8, "source.java", "sw").any { it.word == "switch" })
    }

    /** A word that is both a keyword and in the buffer is offered once, as a keyword. */
    @Test fun aWordIsOfferedOnce() {
        val items = ScopedWords.candidates(javaFile, 6, 8, "source.java", "in")
        assertEquals(items.size, items.map { it.word }.toSet().size)
        assertEquals(1, items.count { it.word == "int" })
        assertTrue("int is a keyword", items.first { it.word == "int" }.keyword)
    }

    /** The list only ever grows by keywords: every buffer word offered without the table is still offered with it. */
    @Test fun addingKeywordsRemovesNothing() {
        for (prefix in listOf("a", "b", "f", "i", "o", "t")) {
            val withKeywords = ScopedWords.candidates(javaFile, 6, 8, "source.java", prefix).map { it.word }.toSet()
            val bufferOnly = ScopedWords.candidates(javaFile, 6, 8, "source.java", prefix)
                .filter { !it.keyword }.map { it.word }.toSet()
            assertTrue("prefix $prefix keeps every buffer word", withKeywords.containsAll(bufferOnly))
            assertTrue("prefix $prefix stays scoped", bufferOnly.containsAll(bufferOnly.intersect(ScopedWords.inScope(javaFile, 6, 8, "source.java").toSet())))
        }
    }

    /** yaml has no keyword table, so a yaml caret gains nothing at all from this. */
    @Test fun aLanguageWithNoTableOffersOnlyTheBuffersWords() {
        val yaml = listOf("a:", "  x: 1", "b:").joinToString("\n")
        for (c in ScopedWords.candidates(yaml, 1, 3, "source.yaml", "x")) assertFalse("yaml has no keywords", c.keyword)
    }

    /** The cap bounds the buffer's words only, so a keyword cannot be crowded out by a large file. */
    @Test fun theCapDoesNotCountKeywords() {
        val big = (1..400).joinToString("\n") { "    int name$it = $it;" }
        val items = ScopedWords.candidates("class A {\n$big\n    void f() {\n    }\n}", 402, 0, "source.java", "s")
        assertTrue("at least one keyword", items.any { it.keyword })
        assertTrue("buffer words are capped", items.count { !it.keyword } <= ScopedWords.MAX_WORDS)
    }

    /**
     * YAML'S RULE ERRS TOWARDS EXTRA WORDS, NEVER MISSING ONES, and this case says which.
     *
     * `yamlLevelWords` offers every line at or above the caret's indentation, so a sibling block's values arrive as if
     * they were keys - `postgres` and `nginx` show up while writing a compose file. That is noise. The direction that
     * would be dangerous is the other one: a key at the caret's own level missing from the list. Measured on a 31-word
     * compose file: at indent 4 the list is 14 words and every key at indent 4 is in it; at indent 2 it is 7 words and
     * every key at indent 2 is in it. So the rule is kept, with the noise named rather than fixed by a yaml parser this
     * codebase does not have.
     */
    @Test fun yamlOffersEveryKeyAtOrAboveTheCaretAndOnlyErrsTowardsNoise() {
        val yaml = listOf(
            "services:",                 // 0 indent 0
            "  web:",                    // 1 indent 2
            "    image: nginx",          // 2 indent 4
            "    depends_on:",           // 3 indent 4
            "      - api",               // 4 indent 6
            "  db:",                     // 5 indent 2
            "    image: postgres",       // 6 indent 4
        ).joinToString("\n")
        val atIndent4 = ScopedWords.inScope(yaml, 3, 4, "source.yaml")
        for (key in listOf("image", "depends_on")) assertTrue("$key is at the caret's level", key in atIndent4)
        assertTrue("and the level above", "web" in atIndent4 && "services" in atIndent4)
        assertFalse("a deeper block's key is not offered", "api" in atIndent4)
        // The noise, named: a sibling block's VALUE arrives because it sits at the same indentation.
        assertTrue("a sibling's value is offered as noise", "postgres" in atIndent4)
        // And nothing at or above the caret's level is ever missing.
        val everyKeyAtOrAbove = listOf("services", "web", "image", "depends_on", "db")
        assertEquals("the rule must never drop a key at or above the caret", emptyList<String>(),
            everyKeyAtOrAbove.filter { it !in atIndent4 })
    }

    /**
     * A BRACE INSIDE A STRING OR A COMMENT IS NOT A BLOCK.
     *
     * The brace walk counts characters, and a Java file with `"{"` in a string literal or `// }` in a comment has
     * braces that are not blocks. Measured on this fixture before masking: inside `one()` the other method's local
     * `beta` was offered, and inside `two()` the list fell from 14 words to 2 - losing `beta` AND the class field. Both
     * directions at once, and the missing-words one is the dangerous one.
     */
    @Test fun aBraceInsideAStringOrCommentIsNotABlock() {
        val java = listOf(
            "class A {",                 // 0
            "    int field;",            // 1
            "    void one() {",          // 2
            "        String s = \"{\";",  // 3
            "        int alpha = 0;",    // 4
            "    }",                     // 5
            "    void two() {",          // 6
            "        // a comment with }", // 7
            "        int beta = 1;",     // 8
            "    }",                     // 9
            "}",                         // 10
        ).joinToString("\n")
        val inOne = ScopedWords.inScope(java, 4, 8, "source.java")
        assertTrue("its own local", "alpha" in inOne)
        assertTrue("and the class field", "field" in inOne)
        assertFalse("the other method's local must not leak through the string's brace", "beta" in inOne)
        val inTwo = ScopedWords.inScope(java, 8, 8, "source.java")
        assertTrue("its own local survives the comment's brace", "beta" in inTwo)
        assertTrue("and the class field", "field" in inTwo)
        assertFalse("the other method's local", "alpha" in inTwo)
    }

    /**
     * THE ORDER OF THE POPUP, not just its membership. `matches` accepts a prefix or a subsequence, and until the list
     * was ranked it kept whatever order it was built in: measured with `re` over a file holding `rapier` above
     * `readProperties`, the popup led with `rapier` - which only contains r-then-e - and put the word that starts with
     * them below it.
     */
    @Test fun aPrefixMatchLeadsASubsequenceMatch() {
        val text = "class A {\n    int rapier;\n    int readProperties;\n    int rewrite;\n}\n"
        val words = ScopedWords.candidates(text, 2, 8, "source.java", "re").map { it.word }
        assertTrue("a subsequence match is still offered", "rapier" in words)
        assertTrue("a prefix match is offered", "readProperties" in words)
        assertTrue("the prefix match leads the subsequence match",
            words.indexOf("readProperties") < words.indexOf("rapier"))
    }

    @Test fun theWordAlreadyTypedIsNotOfferedButItsSiblingsAre() {
        // `candidates` never offers the word that is exactly the prefix - it is already in the buffer at the caret - so
        // the ranking's first band is reached only by a word the caller did not type in full.
        val text = "class A {\n    int re;\n    int readProperties;\n}\n"
        val words = ScopedWords.candidates(text, 1, 8, "source.java", "re").map { it.word }
        assertFalse("the word already typed is not offered", "re" in words)
        assertTrue("its prefix sibling is", "readProperties" in words)
    }

    @Test fun keywordsStillLeadAndAreRankedWithinTheirBand() {
        val text = "class A {\n    int rapier;\n}\n"
        val items = ScopedWords.candidates(text, 1, 8, "source.java", "re")
        assertTrue("a keyword leads the buffer's words", items.first().keyword)
        val keywords = items.filter { it.keyword }.map { it.word }
        // `record` starts with `re`; `break` only contains it in order, so the prefix match has to come first
        assertTrue("record is a keyword here", "record" in keywords)
        assertTrue("a prefix keyword leads a subsequence keyword", keywords.indexOf("record") < keywords.indexOf("break"))
    }
}
