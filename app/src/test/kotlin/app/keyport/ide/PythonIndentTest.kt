package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Enter at the end of a Python block opener. Sora's newline copies the line's own indentation, so `def f():` + Enter put
 * the body in the header's column and the user typed the unit by hand - on a phone that is four taps of a space bar.
 *
 * PythonIndent decides; KpEditor only finds the line and performs it. Every case below is a line a reader writes, and
 * the ones that answer null are the half that matters: an indent added inside a dict literal is worse than no indent,
 * because it moves the caret to a column the expression does not continue at.
 */
class PythonIndentTest {
    private fun enter(line: String, unit: String = "    ") = PythonIndent.afterEnter(line, unit)

    @Test fun aFunctionHeaderIndentsItsBody() {
        assertEquals("def f(): + Enter puts the body one unit in", "\n    ", enter("def f():"))
    }

    @Test fun theIndentIsTheLinesOwnSoANestedBlockGoesDeeper() {
        assertEquals("\n        ", enter("    if x:"))
        assertEquals("a header inside a tab-indented file gets a tab", "\n\t\t", enter("\twhile True:", "\t"))
        assertEquals("a space-indented line in a tab file keeps its spaces and adds a tab", "\n    \t", enter("    def f():", "\t"))
    }

    @Test fun everyHeaderKeywordIsABlockOpener() {
        for (line in listOf("class A(B):", "else:", "try:", "except ValueError:", "finally:", "with open(p) as f:", "while True:", "if (x):")) {
            assertEquals("$line opens a block", "\n    ", enter(line))
        }
    }

    @Test fun aColonInsideBracketsIsAnExpressionNotABlock() {
        // d = {"a": <Enter> continues the dict at the same level; one more unit would be the wrong column
        assertNull(enter("x = {"))
        assertNull(enter("d = {\"a\":"))
        assertNull(enter("t = (1,"))
        assertNull(enter("d = {'a': 1, 'b':"))
    }

    @Test fun aColonInsideAStringOrACommentIsNotSyntax() {
        assertNull(enter("s = \"a:\""))
        assertNull(enter("print('a:#b')"))
        assertNull(enter("# comment:"))
    }

    @Test fun aTrailingCommentDoesNotHideTheHeader() {
        assertEquals("\n    ", enter("if x:  # note"))
        assertEquals("a colon inside the comment is not the one that counts", "\n    ", enter("if x:  # a:b"))
    }

    @Test fun aLineThatOpensNoBlockAnswersNull() {
        assertNull(enter("if x: pass"))
        assertNull(enter("    return x"))
        assertNull(enter("x[1:]"))
        assertNull(enter("    "))
        assertNull(enter(""))
    }
}
