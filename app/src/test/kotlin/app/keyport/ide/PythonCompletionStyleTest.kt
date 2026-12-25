package app.keyport.ide

import io.github.rosemoe.sora.lang.completion.CompletionItemKind
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Picking a completion used to commit its bare name, so a call came in without its brackets and the user typed both of
 * them on a phone keyboard. PythonCompletionStyle decides what a row commits, and it is a pure function so the decision
 * can be proved without a device; CallCompletionItem only performs it.
 *
 * The caret is what makes this a call rather than a pair of empty brackets: it belongs one character from the end, which
 * for "join()" is between the brackets.
 */
class PythonCompletionStyleTest {
    @Test fun aFunctionCommitsItsBracketsWithTheCaretInside() {
        val s = PythonCompletionStyle.forJedi("join", "function")
        assertEquals("join()", s.commit)
        assertEquals("the caret sits between the brackets", 1, s.caretFromEnd)
        assertEquals(CompletionItemKind.Function, s.kind)
    }

    @Test fun aMethodIsAFunctionAndCommitsBracketsToo() {
        // jedi answers "method" for a method; the old mapping had no case for it and gave the row the generic icon
        val s = PythonCompletionStyle.forJedi("append", "method")
        assertEquals("append()", s.commit)
        assertEquals(CompletionItemKind.Function, s.kind)
    }

    @Test fun aClassIsNotGivenBrackets() {
        // a class name is used as a type at least as often as it is called
        val s = PythonCompletionStyle.forJedi("Path", "class")
        assertEquals("Path", s.commit)
        assertEquals(0, s.caretFromEnd)
        assertEquals(CompletionItemKind.Class, s.kind)
    }

    @Test fun everythingElseCommitsItsNameAndKeepsItsIcon() {
        assertEquals("path", PythonCompletionStyle.forJedi("path", "module").commit)
        assertEquals(CompletionItemKind.Module, PythonCompletionStyle.forJedi("path", "module").kind)
        assertEquals(CompletionItemKind.Keyword, PythonCompletionStyle.forJedi("return", "keyword").kind)
        assertEquals(CompletionItemKind.Variable, PythonCompletionStyle.forJedi("items", "param").kind)
        assertEquals(CompletionItemKind.Variable, PythonCompletionStyle.forJedi("value", "instance").kind)
        assertEquals("value", PythonCompletionStyle.forJedi("value", "instance").commit)
        assertEquals(CompletionItemKind.Text, PythonCompletionStyle.forJedi("odd", "mystery").kind)
    }

    @Test fun thePrefixLengthIsNotPartOfTheCommittedText() {
        // the row replaces the typed prefix with this text; "jo" + commit must read "join()" in the buffer, not "jojoin()"
        val s = PythonCompletionStyle.forJedi("join", "function")
        assertEquals("the commit is the whole name, not a suffix", "join()", s.commit)
    }
}
