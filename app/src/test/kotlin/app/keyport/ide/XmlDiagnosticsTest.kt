package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MISMATCHED AND NEVER-CLOSED TAGS IN XML, and the text a tag scanner must not mistake for a tag.
 *
 * XML is strict - every element closes, names are case-sensitive, a closing tag matches the innermost open one - so this
 * is a rule about the text rather than a guess about intent. The scanner still has to survive comments, CDATA, a DOCTYPE
 * with an internal subset, and attribute values containing `<` or `>`; each of those is a test.
 */
class XmlDiagnosticsTest {
    @Test fun aClosingTagThatDoesNotMatchIsReported() {
        val d = Diagnostics.checkXml("<root>\n  <a>\n  </b>\n</root>\n")
        assertEquals(1, d.size)
        assertEquals(2, d.single().line)
        assertEquals(1, d.single().severity)
        assertEquals("xml", d.single().source)
        assertTrue(d.single().message.contains("</b>"))
        assertTrue("the message names the tag that was open", d.single().message.contains("<a>"))
    }

    @Test fun aTagThatIsNeverClosedIsReportedAtTheLineThatOpenedIt() {
        val d = Diagnostics.checkXml("<root>\n  <child>\n")
        assertEquals(2, d.size)
        assertEquals(0, d[0].line)
        assertEquals(1, d[1].line)
        assertTrue(d[1].message.contains("<child>"))
    }

    @Test fun wellFormedNestingIsClean() {
        assertTrue(Diagnostics.checkXml("<root><a x=\"1\"><b/></a></root>").isEmpty())
        assertTrue(Diagnostics.checkXml("<ns:root xmlns:ns=\"u\"><ns:a></ns:a></ns:root>").isEmpty())
        // A closing tag with no open tag at all is a finding of its own.
        assertTrue(Diagnostics.checkXml("</root>").single().message.contains("closes nothing"))
    }

    @Test fun anAttributeValueMayContainTheDelimiters() {
        // The '>' inside the attribute does not end the tag, and the '<' inside it does not open one.
        assertTrue(Diagnostics.checkXml("<a title=\"x > y < z\" other='1>2'/>").isEmpty())
    }

    @Test fun commentsCdataProcessingInstructionsAndDoctypeAreSkipped() {
        assertTrue(Diagnostics.checkXml("<?xml version=\"1.0\"?>\n<!-- <a> -->\n<root><![CDATA[ <b> not a tag ]]></root>\n").isEmpty())
        assertTrue(Diagnostics.checkXml("<!DOCTYPE root [ <!ENTITY e \"v\"> ]>\n<root>&e;</root>\n").isEmpty())
    }

    @Test fun aTagThatEndsAtTheEndOfTheFileSaysSo() {
        val d = Diagnostics.checkXml("<root>\n  <a attr=\"1\"\n")
        assertEquals(1, d.single().line)
        assertTrue(d.single().message.contains("never finished"))
    }

    @Test fun aBareLessThanInTextIsNotInventedIntoATag() {
        // `a < b` is malformed XML too, but that is the parser's finding to make; this scan refuses to guess.
        assertTrue(Diagnostics.checkXml("<a>x < y</a>").isEmpty())
    }

    @Test fun anSvgFixtureIsCleanAndItsBrokenTwinIsNot() {
        val svg = """
            <?xml version="1.0" encoding="UTF-8"?>
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
              <path d="M4 4 L20 20"/>
              <!-- a comment <not a tag> -->
              <g><circle cx="12" cy="12" r="3"/></g>
            </svg>
        """.trimIndent()
        assertTrue(Diagnostics.checkXml(svg).isEmpty())
        assertEquals(1, Diagnostics.checkXml(svg.replace("</svg>", "")).size)
    }

    @Test fun theCheckerIsReachedThroughTheScopeTheEditorProduces() {
        assertEquals("xml", Diagnostics.checkerFor("text.xml"))
        assertEquals("xml", Diagnostics.checkerFor("svg"))
        assertEquals(1, Diagnostics.check("</a>\n", "text.xml").size)
        assertEquals(0, Diagnostics.check("<a/>\n", "text.xml").size)
    }
}
