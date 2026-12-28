package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Config files a Python developer opens every day - .ini, .cfg, .conf, .gitconfig, .editorconfig, .env, .service - all
 * opened grey, because no grammar ships for INI or dotenv and the extension table answered nothing for them. INI is
 * TOML's ancestor and a dotenv file is shell assignment syntax, so they take those grammars the way .tsx takes the
 * TypeScript one.
 *
 * The negative cases are half the claim, and they are the ones a careless version of this would fail: a .env.example is
 * not a .env, and a .npmrc is a config file the app cannot colour honestly - it ships no grammar for it and it is not
 * close to one it does. A Makefile used to be the other example and no longer is: it has a grammar of its own now, so
 * "cannot colour" stopped being true of it. Painting it with the SHELL grammar would still be wrong, and that is why it
 * was grey while nothing shipped a make grammar - a reason that expired rather than a rule.
 */
class SyntaxConfigNameTest {
    @Test fun iniFilesStillTakeTheTomlGrammarDirectly() {
        // THE ALIAS IS FOR FENCES, NOT FOR FILES. markdown asks for source.ini and nothing declared it, so a ```ini block
        // was uncoloured; the alias grammar includes source.toml and declares no rules of its own. A .ini file keeps
        // resolving straight to source.toml, so its colouring, its status line and its checker do not move.
        assertEquals("source.toml", Syntax.scopeFor("setup.ini"))
        assertEquals("source.toml", Syntax.scopeFor("app.cfg"))
    }

    @Test fun iniFamilyTakesTheTomlGrammar() {
        for (name in listOf("setup.ini", "app.cfg", "nginx.conf", "unit.service", ".gitconfig", ".gitmodules", ".editorconfig")) {
            assertEquals("$name is INI-shaped", "source.toml", Syntax.scopeFor(name))
        }
    }

    @Test fun makefilesAndTheRubyNoScriptFamilyAreNamedNotExtended() {
        // None of these has an extension, so ConfigNames is the only table that can recognise them. A Makefile was grey
        // with a dead Ctrl+/; the Ruby files take a grammar the tree already ships, so their names were the whole gap.
        for (n in listOf("Makefile", "makefile", "GNUmakefile")) {
            assertEquals("$n is a Makefile", "source.makefile", Syntax.scopeFor(n))
        }
        for (n in listOf("Gemfile", "Rakefile", "Podfile", "Vagrantfile", "Brewfile", "Guardfile", "Capfile", "Fastfile", "Appraisals")) {
            assertEquals("$n is Ruby by convention", "source.ruby", Syntax.scopeFor(n))
        }
        assertEquals("case does not matter", "source.makefile", Syntax.scopeFor("MAKEFILE"))
        assertEquals("case does not matter here either", "source.ruby", Syntax.scopeFor("gemfile"))
    }

    @Test fun ignoreFilesAreNamedNotExtended() {
        // A .gitignore has no extension, so this is the only table that can recognise it. It was null here before the
        // ignore grammar was vendored, and the file was grey with a dead Ctrl+/ while the same window listed the very
        // files it was ignoring.
        for (name in listOf(".gitignore", ".dockerignore", ".npmignore", ".eslintignore")) {
            assertEquals("$name is an ignore file", "source.ignore", Syntax.scopeFor(name))
        }
        assertEquals("case does not matter here either", "source.ignore", Syntax.scopeFor(".GITIGNORE"))
    }

    @Test fun thePythonLockfilesTakeTheirOwnFormat() {
        // both are read by hand when a resolution has to be explained, and both were grey: the name carries no extension
        assertEquals("Pipfile.lock is JSON", "source.json", Syntax.scopeFor("Pipfile.lock"))
        assertEquals("poetry.lock is TOML", "source.toml", Syntax.scopeFor("poetry.lock"))
        assertEquals("Cargo.lock keeps the mapping it already had", "source.toml", Syntax.scopeFor("Cargo.lock"))
        assertEquals("the Pipfile itself is TOML", "source.toml", Syntax.scopeFor("Pipfile"))
    }

    @Test fun dotenvTakesTheShellGrammar() {
        assertEquals("source.shell", Syntax.scopeFor(".env"))
        assertEquals("source.shell", Syntax.scopeFor("production.env"))
    }

    @Test fun aSuffixedDotenvIsNotADotenv() {
        // .env.example is the template everyone commits; the name is not .env and the extension is not env
        assertNull(Syntax.scopeFor(".env.example"))
        assertNull("a sample and a template are read by a human copying them, not by a runtime", Syntax.scopeFor(".env.sample"))
        assertNull(Syntax.scopeFor(".env.template"))
    }

    @Test fun aDotenvWithAnEnvironmentInItsNameIsADotenv() {
        // the files a Next.js or Vite project actually reads, and they were grey: the name is not .env and the
        // extension is "local", so the status line said "no grammar for .local" about the project's database URL
        for (n in listOf(".env.local", ".env.development", ".env.production", ".env.test", ".env.staging", ".env.LOCAL")) {
            assertEquals("$n is read by the runtime", "source.shell", Syntax.scopeFor(n))
        }
        assertNull("an environment nobody lists stays grey rather than guessed", Syntax.scopeFor(".env.whatever"))
    }

    @Test fun aConfigFileTheAppCannotColourStaysGrey() {
        // A MAKEFILE WAS THE FIRST CASE HERE AND IS NOT ONE ANY MORE: it resolves to source.makefile by name now, so a
        // null assertion on it would assert the opposite of what the app does. The two below still carry the name - the
        // app ships no grammar for either and neither is close to one it does, so grey is the honest answer.
        assertNull(Syntax.scopeFor(".npmrc"))
        assertNull(Syntax.scopeFor(".babelrc"))
    }

    @Test fun theLanguagesThatWereAlreadyMappedStillAre() {
        assertEquals("source.python", Syntax.scopeFor("a.py"))
        assertEquals("source.shell", Syntax.scopeFor("deploy.sh"))
        assertEquals("source.toml", Syntax.scopeFor("Cargo.toml"))
        assertEquals("source.dockerfile", Syntax.scopeFor("Dockerfile"))
        assertNull(Syntax.scopeFor("notes.zzz"))
    }
}
