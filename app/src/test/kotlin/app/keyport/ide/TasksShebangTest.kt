package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A file whose extension is not in the runner map can still say how to run itself.
 *
 * `#!/usr/bin/env python3 -u` and `#!/usr/local/bin/ruby -w` both name an interpreter, and that is a
 * better answer than refusing. The result has the same shape [Tasks.runner] returns, so the caller
 * does not care which one produced it, and anything that is not a shebang falls through to the
 * refusal rather than guessing.
 *
 * The interpreter is never checked for existence here: a shebang naming something the machine does
 * not have maps fine and fails when the shell tries to run it, which is the honest place to fail.
 */
class TasksShebangTest {

    private val py = "/srv/app/\u062a\u0642\u0631\u064a\u0631.py"

    @Test
    fun envWithArguments() {
        assertEquals("python3 -u '$py'", Tasks.runnerFromShebang("#!/usr/bin/env python3 -u", py))
    }

    @Test
    fun envWithItsSplitFlag() {
        assertEquals("python3 -u '$py'", Tasks.runnerFromShebang("#!/usr/bin/env -S python3 -u", py))
        assertEquals("node '$py'", Tasks.runnerFromShebang("#!/usr/bin/env -i node", py))
        assertEquals("node '$py'", Tasks.runnerFromShebang("#!/usr/bin/env -- node", py))
    }

    @Test
    fun envWithAnAssignmentBeforeTheInterpreter() {
        assertEquals("node '$py'", Tasks.runnerFromShebang("#!/usr/bin/env FOO=1 node", py))
    }

    @Test
    fun anAbsoluteInterpreterPath() {
        assertEquals("/usr/local/bin/ruby -w '$py'", Tasks.runnerFromShebang("#!/usr/local/bin/ruby -w", py))
        assertEquals("/bin/sh '$py'", Tasks.runnerFromShebang("#!/bin/sh", py))
    }

    @Test
    fun trailingWhitespaceAndACarriageReturn() {
        assertEquals("/bin/sh '$py'", Tasks.runnerFromShebang("#!/bin/sh   ", py))
        assertEquals("/bin/sh '$py'", Tasks.runnerFromShebang("#!/bin/sh\r", py))
        assertEquals("/bin/sh '$py'", Tasks.runnerFromShebang("#!/bin/sh\t", py))
    }

    @Test
    fun aFirstLineThatIsNotAShebangMapsToNothing() {
        assertNull(Tasks.runnerFromShebang("print(1)", py))
        assertNull(Tasks.runnerFromShebang("// a comment", py))
        assertNull(Tasks.runnerFromShebang(" #!/bin/sh", py))
    }

    @Test
    fun aFileWithNoFirstLineMapsToNothing() {
        assertNull(Tasks.runnerFromShebang(null, py))
        assertNull(Tasks.runnerFromShebang("", py))
        assertNull(Tasks.runnerFromShebang("#!", py))
        assertNull(Tasks.runnerFromShebang("#!/usr/bin/env", py))
        assertNull(Tasks.runnerFromShebang("#!/usr/bin/env -S", py))
    }

    @Test
    fun anInterpreterThatIsNotInstalledStillMaps() {
        assertEquals("python9 '$py'", Tasks.runnerFromShebang("#!/usr/bin/env python9", py))
    }

    @Test
    fun aShebangCannotSmuggleAShellCommand() {
        assertNull(Tasks.runnerFromShebang("#!/bin/sh; rm -rf ~", py))
        assertNull(Tasks.runnerFromShebang("#!/bin/sh -c \"rm -rf ~\"", py))
        assertNull(Tasks.runnerFromShebang("#!/bin/\$(whoami)", py))
        assertNull(Tasks.runnerFromShebang("#!/bin/sh `id`", py))
    }

    @Test
    fun thePathIsQuotedLikeEveryOtherRunner() {
        assertEquals("python3 -u 'a b.py'", Tasks.runnerFromShebang("#!/usr/bin/env python3 -u", "a b.py"))
        assertEquals("python3 -u 'it'\\''s.py'", Tasks.runnerFromShebang("#!/usr/bin/env python3 -u", "it's.py"))
    }

    @Test
    fun aKnownExtensionStillUsesTheMap() {
        assertEquals("python3 -u 'x.py'", Tasks.runner("x.py"))
        assertEquals("node 'x.js'", Tasks.runner("x.js"))
        assertNull(Tasks.runner("x.\u0646\u0635"))
    }
}
