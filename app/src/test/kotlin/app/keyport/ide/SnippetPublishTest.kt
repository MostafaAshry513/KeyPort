package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * What a completion popup is allowed to publish, and it is one rule for all three paths.
 *
 * The two existing callers each publish their own server words and then publish the whole list completionRows returns -
 * and that list contained the server's words as well (SnippetEngine.kt:426-430 builds a word row with an empty detail).
 * So every jedi name in a Python file, and every tsserver name over ssh, was offered TWICE: once with its own kind, and
 * once as a plain-text row whose detail read "snippet: ". No row could see it, because a row that types a prefix and
 * presses Enter commits the first match either way.
 *
 * The contract these cases fix: completionRows returns SNIPPET rows only. Server words are still an input, because a
 * word that equals a snippet prefix has to be dropped from the snippet list - the popup must offer that text once, as
 * the snippet, and the caller's own row for the word is what supplies the second half of that decision.
 */
class SnippetPublishTest {

    private fun rows(prefix: String, lang: String, words: List<String> = emptyList(), max: Int = 50) =
        SnippetEngine.completionRows(prefix, lang, words, max)

    @Test fun aMemberAccessGetsNoSnippetsAndEverythingElseStillDoes() {
        // MEASURED ON A DEVICE (d86b2c24): typing `o`, `s`, `.` logged jedi items=6, items=1, items=0, and the popup
        // that should have carried the object's members carried 12 snippets instead - computePrefix stops at the '.',
        // so the prefix was empty and an empty prefix matches the whole pack. A dot asks for members, not bodies.
        assertFalse(snippetsAllowedFor(true))
        // and the case that makes an empty prefix legitimate is untouched: an explicit completion with nothing typed.
        assertTrue(snippetsAllowedFor(false))
    }

    @Test fun everyRowReturnedIsASnippetRow() {
        val r = rows("if", "shell", listOf("ifconfig", "IFS", "if"))
        // RED FIRST: on the tree this was written against, this assertion failed with the words in the list
        // ([SnippetRow(label=ifconfig, detail=, ...), SnippetRow(label=IFS, detail=, ...)]) - which is the duplicate
        // both callers published. It passes only because completionRows returns snippet rows now.
        assertTrue("a word row came back from completionRows: $r", r.all { it.isSnippet })
        assertTrue(r.none { it.detail.isEmpty() })
    }

    @Test fun aServerWordThatEqualsASnippetPrefixIsNotASecondRow() {
        val r = rows("if", "shell", listOf("if", "ifconfig"))
        assertEquals("the snippet for 'if' is offered once", 1, r.count { it.label == "if" })
        assertTrue("and it is the snippet, not the word", r.first { it.label == "if" }.isSnippet)
    }

    @Test fun aServerWordIsNotOfferedAsASnippet() {
        assertTrue(rows("if", "shell", listOf("ifconfig")).none { it.label == "ifconfig" })
    }

    @Test fun aSnippetRowCarriesTheTextThatWillBeInserted() {
        val funRow = rows("fun", "kotlin").first { it.label == "fun" }
        assertEquals("the kotlin 'fun' snippet inserts its defaults, never its placeholders", "fun name(args): Unit {\n\t\n}", funRow.plain)
    }

    @Test fun snippetsComeShortestPrefixFirstAndTheCapAppliesAfterTheMerge() {
        val r = rows("c", "kotlin", listOf("class"))
        assertEquals(listOf("class"), r.map { it.label })
        assertTrue("a cap of one keeps the shortest prefix", rows("", "kotlin", emptyList(), 1).size == 1)
    }

    @Test fun aLanguageWithNoPackPublishesNothing() {
        assertEquals(emptyList<String>(), rows("fu", "ruby", emptyList()).map { it.label })
        assertEquals(emptyList<String>(), rows("fu", "", emptyList()).map { it.label })
    }
}
