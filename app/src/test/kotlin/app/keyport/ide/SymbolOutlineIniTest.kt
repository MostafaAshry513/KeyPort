package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The outline for the files the colouring treats as TOML or shell but whose own extension says nothing: a dotenv file
 * is named for its environment, and an INI file's keys are what a reader opens it for.
 */
class SymbolOutlineIniTest {
    private val env = "# a comment\nDATABASE_URL=postgres://x\n\n# ANOTHER=1\nPORT = 8080\nlower.key=1\n"

    @Test fun aDotenvFileListsItsKeys() {
        val s = SymbolOutline.extract(env, ".env")
        assertEquals(listOf("DATABASE_URL", "PORT", "lower.key"), s.map { it.name })
        assertEquals(listOf("key", "key", "key"), s.map { it.kind })
    }

    @Test fun aDotenvFileNamedForItsEnvironmentHasAnOutlineToo() {
        // The extension is ".local", so the extension switch answers nothing: this is the case that made the file
        // coloured with an empty breadcrumb.
        assertEquals(listOf("DATABASE_URL", "PORT", "lower.key"),
            SymbolOutline.extract(env, ".env.production.local").map { it.name })
        assertEquals(listOf("DATABASE_URL", "PORT", "lower.key"),
            SymbolOutline.extract(env, ".env.local").map { it.name })
    }

    @Test fun aTemplateStaysWithoutAnOutline() {
        assertTrue(".env.example is a committed template, not a dotenv file",
            SymbolOutline.extract(env, ".env.example").isEmpty())
    }

    @Test fun anIniFileListsItsSectionsAndKeys() {
        val text = "; a comment\n[server]\nhost = localhost\nport = 80\n\n[db]\nurl = x\n"
        val s = SymbolOutline.extract(text, "app.ini")
        assertEquals(listOf("server", "host", "port", "db", "url"), s.map { it.name })
        assertEquals(listOf("table", "key", "key", "table", "key"), s.map { it.kind })
    }

    @Test fun theOtherConfigNamesGetTheSameOutline() {
        val text = "key = 1\n"
        assertEquals(listOf("key"), SymbolOutline.extract(text, "app.cfg").map { it.name })
        assertEquals(listOf("key"), SymbolOutline.extract(text, "app.conf").map { it.name })
        assertEquals(listOf("key"), SymbolOutline.extract(text, "config.env").map { it.name })
        // A systemd unit is INI and the colouring already says so (Syntax.scopeFor maps .service to source.toml), so the
        // outline has to agree with the colouring or the file is coloured with an empty breadcrumb.
        assertEquals(listOf("Unit", "Description", "Service", "ExecStart"), SymbolOutline.extract(
            "[Unit]\nDescription=x\n[Service]\nExecStart=/bin/true\n", "app.service").map { it.name })
    }

    @Test fun aFileTheColouringKnowsByNameHasAnOutlineToo() {
        // These were coloured and had no breadcrumb: the outline's own table knew extensions and the dotenv rule, and
        // nothing else the colouring recognises by name.
        // A lockfile gets the INI outline - its tables AND the keys under them, which is what a reader opens it for.
        assertEquals(listOf("package", "name"), SymbolOutline.extract("[package]\nname = \"x\"\n", "Cargo.lock").map { it.name })
        assertEquals(listOf("core", "bare"), SymbolOutline.extract("[core]\n\tbare = false\n", ".gitconfig").map { it.name })
        // A dotfile shell script gets the shell outline, which lists functions - the same rule a .sh file gets.
        assertEquals(listOf("deploy"), SymbolOutline.extract("deploy() {\n  true\n}\n", ".BASHRC").map { it.name })
        assertEquals(listOf("DATABASE_URL"), SymbolOutline.extract("DATABASE_URL=x\n", ".ENV.LOCAL").map { it.name })
        // The Dockerfile outline names the stage a FROM opens, which is what the rule already did for "Dockerfile".
        assertEquals(listOf("stage 1"), SymbolOutline.extract("FROM alpine:3.19\n", "dockerfile").map { it.name })
    }

    @Test fun aRealTomlFileStillListsTablesAndNotKeys() {
        assertEquals(listOf("package"), SymbolOutline.extract("[package]\nname = \"x\"\n", "Cargo.toml").map { it.name })
    }
}
