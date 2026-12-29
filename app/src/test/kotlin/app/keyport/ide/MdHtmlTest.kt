package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The HTML export: the document, its escaping, and the two notes it has to give the reader.
 *
 * Asserted as text rather than as "contains <p>" because the value here is a file somebody opens in a browser: the
 * structure, the escaping and the stylesheet are the whole product.
 */
class MdHtmlTest {

    @Test fun headingsParagraphsAndCodeBecomeTheirTags() {
        val html = MdHtml.document("# Title\n\ntext\n\n```kotlin\nval x = 1\n```\n").html
        assertTrue(html.contains("<h1>Title</h1>"))
        assertTrue(html.contains("<p>text</p>"))
        assertTrue(html.contains("<pre dir=\"ltr\"><code class=\"language-kotlin\" dir=\"ltr\">val x = 1</code></pre>"))
        assertTrue(html.startsWith("<!DOCTYPE html>"))
        assertTrue(html.trimEnd().endsWith("</html>"))
    }

    @Test fun textIsEscapedRatherThanPassedThrough() {
        val html = MdHtml.document("a <script>alert(1)</script> & b\n").html
        assertTrue(html.contains("&lt;script&gt;"))
        assertFalse("no live script tag in the output", html.contains("<script>"))
        assertTrue(html.contains("&amp;"))
    }

    @Test fun inlineSpansBecomeTheirTags() {
        val html = MdHtml.document("**b** *i* ~~s~~ `c` [l](https://x.test \"t\") ![a](p.png)\n").html
        assertTrue(html.contains("<strong>b</strong>"))
        assertTrue(html.contains("<em>i</em>"))
        assertTrue(html.contains("<del>s</del>"))
        assertTrue(html.contains("<code dir=\"ltr\">c</code>"))
        assertTrue(html.contains("<a href=\"https://x.test\" title=\"t\">l</a>"))
        assertTrue(html.contains("<img src=\"p.png\" alt=\"a\">"))
    }

    @Test fun listsKeepTheirKindAndTheirTaskState() {
        val html = MdHtml.document("- [x] done\n- [ ] todo\n\n1. one\n").html
        assertTrue(html.contains("<ul>"))
        assertTrue(html.contains("<input type=\"checkbox\" checked disabled"))
        assertTrue(html.contains("<input type=\"checkbox\" disabled"))
        assertTrue(html.contains("<ol>"))
    }

    @Test fun tablesCarryTheirAlignment() {
        val html = MdHtml.document("| a | b |\n|:--|--:|\n| 1 | 2 |\n").html
        assertTrue(html.contains("<th style=\"text-align:left\">a</th>"))
        assertTrue(html.contains("<th style=\"text-align:right\">b</th>"))
        assertTrue(html.contains("<td style=\"text-align:left\">1</td>"))
    }

    @Test fun aQuoteAndARuleBecomeTheirTags() {
        val html = MdHtml.document("> quoted\n\n---\n").html
        assertTrue(html.contains("<blockquote>"))
        assertTrue(html.contains("<hr>"))
    }

    @Test fun theTitleComesFromTheFirstHeadingUnlessItIsGiven() {
        assertTrue(MdHtml.document("# My Doc\n").html.contains("<title>My Doc</title>"))
        assertTrue(MdHtml.document("# My Doc\n", title = "Other").html.contains("<title>Other</title>"))
        assertTrue(MdHtml.document("no heading here\n").html.contains("<title>Document</title>"))
    }

    @Test fun rawHtmlInTheSourceIsReportedNotSilentlyEscaped() {
        val out = MdHtml.document("<div>hi</div>\n")
        assertTrue(out.notes.any { it.contains("raw HTML") })
    }

    @Test fun aRelativeTargetIsReported() {
        val out = MdHtml.document("![shot](pics/a.png)\n")
        assertTrue("the reader has to know the path is relative: " + out.notes, out.notes.any { it.contains("relative") })
    }

    @Test fun anAbsoluteTargetIsNotReported() {
        val out = MdHtml.document("![shot](https://x.test/a.png)\n")
        assertTrue("nothing to warn about: " + out.notes, out.notes.isEmpty())
    }
    @Test fun aFootnoteReferenceLandsOnTheNoteItNames() {
        val html = MdHtml.document("text[^1] and more[^2]\n\n[^1]: the first note\n\n[^2]: the second note\n").html
        assertTrue("the reference must be written", html.contains("href=\"#fn-1\""))
        assertTrue("the first note must define the anchor the reference names", html.contains("id=\"fn-1\""))
        assertTrue(html.contains("href=\"#fn-2\""))
        assertTrue(html.contains("id=\"fn-2\""))
    }

    @Test fun everyFragmentReferenceInTheFileHasATarget() {
        // The general form of the test above, so a future anchor scheme cannot be added without its target: every
        // href="#x" in the document must have an id="x" somewhere in the same file.
        val html = MdHtml.document(
            "a[^one] b[^two]\n\n[^one]: first\n\n[^two]: second\n"
        ).html
        val targets = Regex("href=\"#([^\"]+)\"").findAll(html).map { it.groupValues[1] }.toSet()
        val ids = Regex("id=\"([^\"]+)\"").findAll(html).map { it.groupValues[1] }.toSet()
        assertTrue("no fragment references were written, so this test proves nothing", targets.isNotEmpty())
        assertEquals("a fragment link with no target: " + (targets - ids), emptySet<String>(), targets - ids)
    }

    @Test fun aNoteLinksBackToTheReferenceThatCitedIt() {
        val html = MdHtml.document("text[^1]\n\n[^1]: the note\n").html
        assertTrue("the reference must carry the anchor the note returns to", html.contains("id=\"fnref-1\""))
        assertTrue("the note must link back to it", html.contains("href=\"#fnref-1\""))
    }

    @Test fun aNoteCitedTwiceIsBackLinkedToOneReferenceAndOnlyOneIdIsWritten() {
        // Two references, one note. Two elements with one id is invalid HTML that a browser resolves by guessing, so the
        // FIRST reference carries the anchor and the back-link returns there.
        val html = MdHtml.document("one[^a] and two[^a]\n\n[^a]: the note\n").html
        assertEquals("the id must appear exactly once", 1, Regex("id=\"fnref-1\"").findAll(html).count())
        assertEquals("the note links back once", 1, Regex("href=\"#fnref-1\"").findAll(html).count())
        assertTrue("both references still point at the note", Regex("href=\"#fn-1\"").findAll(html).count() == 2)
    }

    @Test fun aTaskCheckboxSaysWhatItTicks() {
        val html = MdHtml.document("- [x] ship the release\n- [ ] write the notes\n").html
        assertTrue("a ticked item names itself", html.contains("aria-label=\"ship the release\""))
        assertTrue("an unticked item names itself too", html.contains("aria-label=\"write the notes\""))
    }

    @Test fun aTaskCheckboxNameIsTheItemsTextAndNotItsMarkup() {
        val html = MdHtml.document("- [ ] **bold** and `code`\n").html
        assertTrue("the name is the words, not the tags", html.contains("aria-label=\"bold and code\""))
    }

    @Test fun anOrdinaryListItemGetsNoCheckboxAndNoName() {
        val html = MdHtml.document("- plain item\n").html
        assertFalse("only a task item carries a checkbox", html.contains("type=\"checkbox\""))
    }

    @Test fun aBlankTitleFallsBackToTheHeadingRatherThanAnEmptyTag() {
        val html = MdHtml.document("# Real Title\n\nbody\n", title = "").html
        assertTrue("the heading names the page", html.contains("<title>Real Title</title>"))
        assertFalse(html.contains("<title></title>"))
    }

    @Test fun aBlankTitleAndNoHeadingFallsBackToDocument() {
        val html = MdHtml.document("body only\n", title = "   ").html
        assertTrue(html.contains("<title>Document</title>"))
    }

    @Test fun aFootnoteReferenceIsRaisedAboveTheLine() {
        // Rendered in a browser before this, the reference was a stray "1" in the sentence: a reader cannot tell a note
        // marker from a digit the author typed.
        val html = MdHtml.document("text[^1]\n\n[^1]: the note\n").html
        assertTrue(html.contains("<sup>1</sup>"))
        assertTrue("the anchor and the link survive the wrapper", html.contains("id=\"fnref-1\""))
        assertTrue(html.contains("href=\"#fn-1\""))
    }

}
