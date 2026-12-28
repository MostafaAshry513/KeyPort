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
        "source.java", "source.kotlin", "source.js", "source.js.jsx", "source.shell",
        "source.go", "source.rust", "source.c", "source.cpp",
    )

    private val scopesWithoutATable = listOf(
        "source.python", "source.yaml", "source.toml", "source.sql", "source.dockerfile",
        "source.ts", "text.html.markdown", "source.json", null,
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
}
