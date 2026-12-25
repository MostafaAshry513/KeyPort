package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Which names are dotenv files, run on the host: the rule feeds the extension table, which cannot be compiled without
 * Android, so a rule checked only on a device is a rule checked late.
 */
class DotenvNameTest {
    @Test fun anEnvironmentSuffixIsADotenvFile() {
        assertEquals("source.shell", DotenvName.scope(".env.local"))
        assertEquals("source.shell", DotenvName.scope(".env.development"))
        assertEquals("source.shell", DotenvName.scope(".env.production"))
        assertEquals("source.shell", DotenvName.scope(".env.test"))
    }

    /**
     * Next.js reads four files per environment and the .local one wins over the plain one, so `.env.production.local`
     * is the file a developer actually edits - and it was the only one of the four that opened grey, because the
     * suffix after the environment is not an environment.
     */
    @Test fun anEnvironmentThenLocalIsStillADotenvFile() {
        assertEquals("source.shell", DotenvName.scope(".env.production.local"))
        assertEquals("source.shell", DotenvName.scope(".env.development.local"))
        assertEquals("source.shell", DotenvName.scope(".env.test.local"))
        assertEquals("source.shell", DotenvName.scope(".env.local.local"))
    }

    @Test fun aTemplateIsLeftAlone() {
        assertNull(".env.example is committed with placeholders and no runtime reads it", DotenvName.scope(".env.example"))
        assertNull(DotenvName.scope(".env.sample"))
        assertNull(DotenvName.scope(".env.template"))
        assertNull("a template with an environment in it is still a template", DotenvName.scope(".env.local.example"))
    }

    @Test fun aNameThatIsNotAnEnvironmentIsNotADotenvFile() {
        assertNull("the bare file is CONFIG_BY_NAME's, not this rule's", DotenvName.scope(".env"))
        assertNull(DotenvName.scope(".env."))
        assertNull(DotenvName.scope(".envrc"))
        assertNull(DotenvName.scope(".env.production.bak"))
        assertNull("the rule is case-sensitive, like every other name rule in the table", DotenvName.scope(".ENV.LOCAL"))
    }
}
