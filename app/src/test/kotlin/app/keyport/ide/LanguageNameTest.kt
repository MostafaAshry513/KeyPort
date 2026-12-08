package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The status line's name for a document, as strings, because the device row can only see the rendered line.
 *
 * A file with no grammar used to read "Plain text", which is exactly what a grammar that loaded and produced nothing
 * reads, so a .rb file was indistinguishable from a broken grammar. The table already knows it has no spec for ruby, so
 * it says so and names the extension: "Plain text, no grammar for .rb".
 *
 * The shapes that must stay plain are the ones where an extension would be a lie: a name with no dot (Makefile), a
 * dotfile (.bashrc, where the dot introduces the name), a trailing dot, and no name at all.
 */
class LanguageNameTest {
    @Test fun aKnownScopeKeepsItsName() = assertEquals("Python", Syntax.languageName("source.python", "p5.py"))

    @Test fun anUnknownExtensionIsNamed() = assertEquals("Plain text, no grammar for .rb", Syntax.languageName(null, "notes.rb"))

    @Test fun theExtensionIsLowercased() = assertEquals("Plain text, no grammar for .rb", Syntax.languageName(null, "NOTES.RB"))

    @Test fun aNameWithNoDotStaysPlain() = assertEquals("Plain text", Syntax.languageName(null, "Makefile"))

    @Test fun aDotfileIsANameNotAnExtension() = assertEquals("Plain text", Syntax.languageName(null, ".bashrc"))

    @Test fun aTrailingDotHasNoExtension() = assertEquals("Plain text", Syntax.languageName(null, "notes."))

    @Test fun aMissingNameStaysPlain() = assertEquals("Plain text", Syntax.languageName(null, null))

    @Test fun theOldOneArgumentFormStillReadsPlain() = assertEquals("Plain text", Syntax.languageName(null))
}
