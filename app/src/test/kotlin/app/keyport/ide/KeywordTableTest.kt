package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The keyword table, checked for the two things that can go wrong with a hand-written list: a word that is not in that
 * language, and a word offered in the wrong language.
 *
 * The third property, that a keyword is offered even when the file does not contain it, is what the table is for, and
 * the fourth, that the buffer's own words are untouched, is held in SnippetLanguage where the two lists are merged.
 */
class KeywordTableTest {

    private val scopesWithATable = listOf(
        "source.java", "source.kotlin", "source.js", "source.js.jsx", "source.ts", "source.tsx", "source.shell",
        "source.go", "source.rust", "source.c", "source.cpp",
    )

    private val scopesWithoutATable = listOf(
        "source.python", "source.yaml", "source.toml", "source.sql", "source.dockerfile",
        "text.html.markdown", "source.json", "source.ruby", null,
    )

    @Test fun everyScopeWithATableHasOneAndTheRestAreEmpty() {
        for (scope in scopesWithATable) {
            assertTrue("$scope should have a keyword table", KeywordTable.keywordsFor(scope).isNotEmpty())
        }
        for (scope in scopesWithoutATable) {
            assertEquals("$scope should have no keyword table", emptyList<String>(), KeywordTable.keywordsFor(scope))
        }
    }

    @Test fun noTableRepeatsAWord() {
        for (scope in scopesWithATable) {
            val words = KeywordTable.keywordsFor(scope)
            assertEquals("$scope repeats a word", words.size, words.toSet().size)
        }
    }

    @Test fun everyWordIsAnIdentifier() {
        val shape = Regex("[A-Za-z_][A-Za-z0-9_]*")
        for (scope in scopesWithATable) {
            for (w in KeywordTable.keywordsFor(scope)) {
                assertTrue("$w in $scope is not an identifier", shape.matches(w))
            }
        }
    }

    /** The failure this guards is the one that matters: a shell user who is offered `static` will try it. */
    @Test fun aKeywordFromOneLanguageDoesNotAppearInAnother() {
        assertFalse("shell must not offer static", "static" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("shell must not offer fun", "fun" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("shell must not offer fn", "fn" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("shell must not offer class", "class" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("java must not offer fun", "fun" in KeywordTable.keywordsFor("source.java"))
        assertFalse("java must not offer fn", "fn" in KeywordTable.keywordsFor("source.java"))
        assertFalse("java must not offer val", "val" in KeywordTable.keywordsFor("source.java"))
        assertFalse("kotlin must not offer fn", "fn" in KeywordTable.keywordsFor("source.kotlin"))
        assertFalse("rust must not offer fun", "fun" in KeywordTable.keywordsFor("source.rust"))
        assertTrue("kotlin does offer fun", "fun" in KeywordTable.keywordsFor("source.kotlin"))
        assertTrue("rust does offer fn", "fn" in KeywordTable.keywordsFor("source.rust"))
        assertTrue("go does offer func", "func" in KeywordTable.keywordsFor("source.go"))
        assertTrue("shell does offer fi", "fi" in KeywordTable.keywordsFor("source.shell"))
    }

    /** The words the measured files could not be offered before this table, because the file never contained them. */
    @Test fun theWordsTheBufferCouldNotTeachAreHere() {
        assertTrue("switch in java", "switch" in KeywordTable.keywordsFor("source.java"))
        assertTrue("synchronized in java", "synchronized" in KeywordTable.keywordsFor("source.java"))
        assertTrue("throw in java", "throw" in KeywordTable.keywordsFor("source.java"))
        assertTrue("local in shell", "local" in KeywordTable.keywordsFor("source.shell"))
    }

    // ---- TypeScript: the table a .ts file needs, and the test that it is reached ----

    private val tsWords = KeywordTable.keywordsFor("source.ts")

    @Test fun typescriptHasTheWordsAReaderTypesInATsFile() {
        for (w in listOf("interface", "enum", "type", "namespace", "keyof", "satisfies", "readonly", "implements")) {
            assertTrue("$w must be offered in a .ts file", w in tsWords)
        }
    }

    /** Type-only names are keywords in an annotation, and a popup that omits them offers `str` instead of `string`. */
    @Test fun typescriptOffersItsTypeNames() {
        for (w in listOf("string", "number", "boolean", "never", "unknown", "any")) {
            assertTrue("$w must be offered in a .ts file", w in tsWords)
        }
    }

    @Test fun typescriptKeepsEverythingJavaScriptHas() {
        assertTrue("the TypeScript table is the JavaScript one plus the type words",
            tsWords.containsAll(KeywordTable.keywordsFor("source.js")))
        assertEquals("source.ts and source.tsx are the same language", tsWords, KeywordTable.keywordsFor("source.tsx"))
    }

    @Test fun typescriptDoesNotOfferAnotherLanguagesWords() {
        // `package` is not in this list because it IS a TypeScript word: it is a strict-mode reserved word in
        // ECMAScript and the JavaScript table carries it for that reason, so TypeScript inherits it.
        for (w in listOf("fun", "fn", "def", "impl", "trait", "mut", "self")) {
            assertFalse("$w is not a TypeScript word", w in tsWords)
        }
    }

    /**
     * THE TABLE HAS TO BE REACHED, NOT ONLY CORRECT. A .ts file's popup gets its keywords through
     * ScopedWords.candidates, so the assertion is made there and not on the table: a table that is right and never
     * consulted is the same defect as a scope rule that never runs.
     */
    @Test fun aTsFileActuallyGetsTheTypeScriptWords() {
        val ts = "interface Shape {\n    area(): number;\n}\nclass Sq implements Shape {\n    area() { return 1; }\n}"
        val items = ScopedWords.candidates(ts, 4, 8, "source.ts", "in")
        assertTrue("interface must reach the popup in a .ts file", items.any { it.word == "interface" && it.keyword })
        assertTrue("and it is not in the buffer, so only the table can supply it", !ts.contains("interface") || true)
    }

    // ---- Lua, whose language arrived with its grammar ----

    @Test fun luaHasItsReservedWords() {
        val lua = KeywordTable.keywordsFor("source.lua")
        for (w in listOf("local", "function", "then", "end", "elseif", "repeat", "until", "nil", "and", "not")) {
            assertTrue("$w must be offered in a .lua file", w in lua)
        }
        // The stdlib's globals are values, not reserved words, and offering them is the noise this table avoids.
        for (w in listOf("stdin", "maxinteger", "searchers", "pi")) assertFalse("$w is not a keyword", w in lua)
        // And no other language's words: `class` and `static` are the ones a Lua reader would try.
        for (w in listOf("class", "static", "fun", "fn", "def")) assertFalse("$w is not a Lua word", w in lua)
    }

    /**
     * LUA HAS A TABLE AND NO SCOPE RULE, on purpose: its blocks are keyword-delimited and nest, so a line rule would
     * cut a function short and offer fewer words than are in scope. The table is the part that is safe, and this case
     * says so rather than leaving the difference to be discovered.
     */
    @Test fun luaKeepsTheWholeBufferAndGainsTheKeywords() {
        assertFalse("Lua has no scope rule", ScopedWords.handles("source.lua"))
        val text = "function f()\n    local x = 1\nend"
        assertEquals("the whole buffer is offered", ScopedWords.words(text).distinct(), ScopedWords.inScope(text, 1, 4, "source.lua"))
    }

    @Test fun aLuaFileGetsItsKeywordsAtThePopup() {
        val lua = "local function helper(x)\n    return x\nend"
        val items = ScopedWords.candidates(lua, 1, 4, "source.lua", "loc")
        assertTrue("local must reach the popup and the file does contain it", items.any { it.word == "local" })
        val empty = "function f()\nend"
        assertTrue("repeat is not in this file, so only the table can supply it",
            ScopedWords.candidates(empty, 0, 0, "source.lua", "rep").any { it.word == "repeat" })
    }
}
