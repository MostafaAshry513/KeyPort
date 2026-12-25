package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test

/**
 * An extension the colouring resolves is an extension with an outline.
 *
 * The extension table in Syntax answers a grammar for .pyx, .pxd, .svg, .ino, .c++ and .h++, and the status line names
 * each of them (Python, XML, C++). [SymbolOutline.languageFor] answered null for all six, so those files opened coloured
 * and named with an empty breadcrumb - the state .rb was in before the Ruby grammar landed. These assertions are the
 * ones that fail on that tree: each names the extension, and the expected language is the outline's own name for it,
 * not merely "not null", so a mapping that resolves to the wrong rule reds here too.
 */
class SymbolOutlineExtensionsTest {
    @Test fun theCythonExtensionsTakeThePythonOutline() {
        assertEquals("python", SymbolOutline.languageFor("setup.pyx"))
        assertEquals("python", SymbolOutline.languageFor("api.pxd"))
    }

    @Test fun anSvgTakesTheMarkupOutline() {
        assertEquals("xml", SymbolOutline.languageFor("logo.svg"))
    }

    @Test fun theArduinoAndPlusPlusExtensionsTakeTheCOutline() {
        assertEquals("c", SymbolOutline.languageFor("sketch.ino"))
        assertEquals("c", SymbolOutline.languageFor("widget.c++"))
        assertEquals("c", SymbolOutline.languageFor("widget.h++"))
    }

    /** The names the table already answered, so the six above cannot be satisfied by widening every branch. */
    @Test fun theExtensionsThatAlreadyWorkedStillResolve() {
        assertEquals("python", SymbolOutline.languageFor("a.py"))
        assertEquals("python", SymbolOutline.languageFor("a.pyi"))
        assertEquals("xml", SymbolOutline.languageFor("a.xml"))
        assertEquals("c", SymbolOutline.languageFor("a.cpp"))
        assertEquals("js", SymbolOutline.languageFor("a.tsx"))
        assertEquals("ruby", SymbolOutline.languageFor("a.rb"))
        assertNotNull(SymbolOutline.languageFor("Dockerfile"))
    }

    /** The extension is read without regard to case, the same way every other name rule here is. */
    @Test fun theExtensionIsReadWithoutRegardToCase() {
        assertEquals("python", SymbolOutline.languageFor("SETUP.PYX"))
        assertEquals("xml", SymbolOutline.languageFor("Logo.SVG"))
        assertEquals("c", SymbolOutline.languageFor("Sketch.INO"))
    }
}
