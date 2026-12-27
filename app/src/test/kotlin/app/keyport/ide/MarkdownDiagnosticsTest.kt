package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AN UNCLOSED CODE FENCE, and the fences that are content rather than a close.
 *
 * The mistake is quiet in the worst way: the page below the opening line renders as one grey block, so the document looks
 * truncated and nothing says which line did it. The rule the checker applies is CommonMark's - same character, at least
 * as long, nothing else on the line - and the shapes that look like a close but are not are the tests that matter here.
 */
class MarkdownDiagnosticsTest {
    @Test fun aFenceThatIsNeverClosedIsReportedAtTheLineThatOpenedIt() {
        val d = Diagnostics.checkMarkdown("# Title\n\n```\ncode\n")
        assertEquals(1, d.size)
        assertEquals(2, d.single().line)
        assertEquals(0, d.single().col)
        assertEquals(1, d.single().severity)
        assertEquals("markdown", d.single().source)
        assertEquals("MD-FENCE", d.single().code)
    }

    @Test fun aClosedFenceIsClean() {
        assertTrue(Diagnostics.checkMarkdown("```\ncode\n```\n").isEmpty())
        assertTrue(Diagnostics.checkMarkdown("```kotlin\nval a = 1\n```\n").isEmpty())
        assertTrue(Diagnostics.checkMarkdown("~~~\ncode\n~~~\n").isEmpty())
    }

    @Test fun aLongerFenceClosesAShorterOneAndAViceVersaFenceDoesNot() {
        assertTrue(Diagnostics.checkMarkdown("````\n```\ncode\n```\n````\n").isEmpty())
        // A tilde fence cannot close a backtick block, so this one is unclosed.
        assertEquals(0, Diagnostics.checkMarkdown("```\n~~~\n").single().line)
    }

    @Test fun aFenceLineWithTextAfterItIsContentNotAClose() {
        // ```kotlin inside a block is the block's content; the block is still open at the end of the file.
        val d = Diagnostics.checkMarkdown("```\n```kotlin\nval a = 1\n")
        assertEquals(0, d.single().line)
        assertTrue(Diagnostics.checkMarkdown("```\n```kotlin\ncode\n```\n").isEmpty())
    }

    @Test fun anIndentedFenceIsAnIndentedCodeBlock() {
        assertTrue(Diagnostics.checkMarkdown("text\n\n    ```\n    code\n").isEmpty())
    }

    @Test fun fencesInsideABlockQuoteAreLeftAlone() {
        // Reading a quoted fence needs the quote context this checker does not keep; saying nothing is not a claim that
        // the document is fine, it is refusing to guess.
        assertTrue(Diagnostics.checkMarkdown("> ```\n> code\n> ```\n").isEmpty())
        assertTrue(Diagnostics.checkMarkdown("> ```\n> code\n").isEmpty())
    }

    @Test fun aRealReadmeIsClean() {
        val text = """
            # KeyPort

            Run the tests:

            ```bash
            gradle :app:testDebugUnitTest
            ```

            And a tilde block:

            ~~~
            plain
            ~~~

            A table:

            | a | b |
            |---|---|
            | 1 | 2 |
        """.trimIndent()
        assertTrue(Diagnostics.checkMarkdown(text).isEmpty())
    }

    @Test fun theCheckerIsReachedThroughTheScopeTheEditorProduces() {
        assertEquals("markdown", Diagnostics.checkerFor("text.html.markdown"))
        assertEquals("markdown", Diagnostics.checkerFor("md"))
        assertEquals(1, Diagnostics.check("*\n```\nopen\n", "text.html.markdown").size)
        assertEquals(0, Diagnostics.check("*\n```\nok\n```\n", "text.html.markdown").size)
    }
}
