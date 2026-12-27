package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The names a file is a language by, and the case rule: the same name in another case is the same file. Android's
 * filesystem is case-insensitive, so `Dockerfile` and `dockerfile` are one file there, and the tables used to answer
 * differently depending on which spelling the provider reported - grey for one, coloured for the other, while
 * SymbolOutline (which lowercases) drew a Dockerfile breadcrumb for both.
 */
class ConfigNamesTest {
    @Test fun aDockerfileIsADockerfileInAnyCase() {
        for (n in listOf("Dockerfile", "dockerfile", "DOCKERFILE", "Dockerfile.dev", "dockerfile.test")) {
            assertEquals("$n is a Dockerfile", "source.dockerfile", ConfigNames.scope(n))
        }
        assertEquals("source.dockerfile", ConfigNames.scope("Containerfile"))
        assertEquals("source.dockerfile", ConfigNames.scope("containerfile"))
    }

    @Test fun theLockfilesAndPipfileAreRecognisedInAnyCase() {
        assertEquals("source.toml", ConfigNames.scope("Cargo.lock"))
        assertEquals("source.toml", ConfigNames.scope("cargo.lock"))
        assertEquals("source.toml", ConfigNames.scope("Pipfile"))
        assertEquals("source.toml", ConfigNames.scope("pipfile"))
        assertEquals("source.json", ConfigNames.scope("Pipfile.lock"))
        assertEquals("source.json", ConfigNames.scope("pipfile.lock"))
        assertEquals("source.toml", ConfigNames.scope("poetry.lock"))
    }

    @Test fun shellDotfilesAreShellInAnyCase() {
        assertEquals("source.shell", ConfigNames.scope(".bashrc"))
        assertEquals("source.shell", ConfigNames.scope(".BASHRC"))
        assertEquals("source.shell", ConfigNames.scope(".zshrc"))
    }

    @Test fun theDotenvRuleIsAskedWithTheSameCaseFoldedName() {
        assertEquals("source.shell", ConfigNames.scope(".env"))
        assertEquals("source.shell", ConfigNames.scope(".ENV"))
        assertEquals("source.shell", ConfigNames.scope(".env.local"))
        assertEquals("source.shell", ConfigNames.scope(".ENV.LOCAL"))
        assertEquals("source.shell", ConfigNames.scope(".env.production.local"))
        assertEquals("source.shell", ConfigNames.scope(".ENV.PRODUCTION.LOCAL"))
    }

    @Test fun whatWasRefusedIsStillRefused() {
        // AN IGNORE FILE IS NOT A SHELL SCRIPT AND IS NOT UNNAMED EITHER: it is its own language now, with one rule.
        assertEquals("an ignore file is its own language", "source.ignore", ConfigNames.scope(".gitignore"))
        assertNull(ConfigNames.scope(".npmrc"))
        assertNull("a template dotenv file is committed with placeholders and no runtime reads it", ConfigNames.scope(".env.example"))
        assertNull("a name that is not one of the app's is not coloured by this rule", ConfigNames.scope("notes.zzz"))
    }
}
