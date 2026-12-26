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
        assertTrue(html.contains("<pre><code class=\"language-kotlin\">val x = 1</code></pre>"))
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
        assertTrue(html.contains("<code>c</code>"))
        assertTrue(html.contains("<a href=\"https://x.test\" title=\"t\">l</a>"))
        assertTrue(html.contains("<img src=\"p.png\" alt=\"a\">"))
    }

    @Test fun listsKeepTheirKindAndTheirTaskState() {
        val html = MdHtml.document("- [x] done\n- [ ] todo\n\n1. one\n").html
        assertTrue(html.contains("<ul>"))
        assertTrue(html.contains("<input type=\"checkbox\" checked disabled>"))
        assertTrue(html.contains("<input type=\"checkbox\" disabled>"))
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
}
