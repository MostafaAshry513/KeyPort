package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * scopeFor() is the one place a file name becomes a language, and a missing extension there is invisible: the file
 * opens, the status line says it has no grammar, and nothing else in the app is wrong. That is how .pyi, .pxd and .pyx
 * opened as plain text - Python projects are full of stub files, and the table had a single extension for the language.
 *
 * These pin the whole table, not only the three that were added: the mapping is one line per language and a rewrite
 * that drops a case would otherwise only show up as a grey file on a device.
 */
class SyntaxScopeForTest {
    @Test fun pythonStubsAndCythonTakeThePythonGrammar() {
        assertEquals("source.python", Syntax.scopeFor("types.pyi"))
        assertEquals("source.python", Syntax.scopeFor("module.pxd"))
        assertEquals("source.python", Syntax.scopeFor("module.pyx"))
    }

    @Test fun theExtensionIsMatchedRegardlessOfCase() {
        assertEquals("source.python", Syntax.scopeFor("TYPES.PYI"))
    }

    @Test fun theLanguagesThatWereAlreadyMappedStillAre() {
        assertEquals("source.python", Syntax.scopeFor("a.py"))
        assertEquals("source.kotlin", Syntax.scopeFor("a.kt"))
        assertEquals("source.java", Syntax.scopeFor("A.java"))
        assertEquals("source.cpp", Syntax.scopeFor("a.hpp"))
        assertEquals("source.yaml", Syntax.scopeFor("a.yml"))
        assertEquals("source.dockerfile", Syntax.scopeFor("Dockerfile"))
        assertEquals("source.toml", Syntax.scopeFor("Cargo.lock"))
    }

    @Test fun theCssPreprocessorsTakeTheirOwnGrammars() {
        assertEquals("source.css.scss", Syntax.scopeFor("theme.scss"))
        assertEquals("source.css.less", Syntax.scopeFor("theme.less"))
        assertEquals("plain css keeps the css grammar", "source.css", Syntax.scopeFor("theme.css"))
    }

    @Test fun makeFragmentsTakeTheMakeGrammarByExtension() {
        // .mk and .make are what a project calls an included fragment of its Makefile; the file named Makefile itself has
        // no extension and is answered by ConfigNames, which the config-name test holds.
        assertEquals("source.makefile", Syntax.scopeFor("rules.mk"))
        assertEquals("source.makefile", Syntax.scopeFor("common.make"))
    }

    @Test fun ignoreFilesTakeTheIgnoreGrammarByName() {
        // NO EXTENSION TO MATCH: .gitignore is a name, so the extension table cannot answer it and ConfigNames must.
        // Before this it came back null, which is why a .gitignore was grey and its Ctrl+/ did nothing.
        assertEquals("source.ignore", Syntax.scopeFor(".gitignore"))
        assertEquals("source.ignore", Syntax.scopeFor(".dockerignore"))
        assertEquals("source.ignore", Syntax.scopeFor(".npmignore"))
        assertEquals("source.ignore", Syntax.scopeFor(".eslintignore"))
        // a file that merely starts the same way is not one
        assertNull(Syntax.scopeFor(".gitignore.bak"))
    }

    @Test fun gradleBuildScriptsAndGroovyScriptsTakeTheGroovyGrammar() {
        assertEquals("source.groovy", Syntax.scopeFor("build.gradle"))
        assertEquals("source.groovy", Syntax.scopeFor("settings.gradle"))
        assertEquals("source.groovy", Syntax.scopeFor("deploy.groovy"))
        assertEquals("source.groovy", Syntax.scopeFor("x.gvy"))
        // the Kotlin DSL is not Groovy: build.gradle.kts keeps the Kotlin grammar it already had
        assertEquals("source.kotlin", Syntax.scopeFor("build.gradle.kts"))
    }

    @Test fun phpFilesAndTemplatesTakeThePhpGrammar() {
        assertEquals("source.php", Syntax.scopeFor("index.php"))
        assertEquals("source.php", Syntax.scopeFor("template.phtml"))
        assertEquals("source.php", Syntax.scopeFor("INDEX.PHP"))
    }

    @Test fun aFileWithNoLanguageStaysWithoutOne() {
        assertNull("a file the table does not name must not be given a language", Syntax.scopeFor("notes.zzz"))
        assertNull("a dotfile is a name, not an extension", Syntax.scopeFor(".prettierrc"))
    }
}
