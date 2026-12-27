package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GIT: STAGE / UNSTAGE CURRENT FILE - the active server tab, not the whole tree.
 *
 * The path handed to git must be the file's path relative to the server folder, with the separator boundary kept so a
 * sibling folder whose name starts with the root is not mistaken for inside it. The palette rows delegate to gitRun,
 * the same door Stage All uses; the real git call is exercised by the git tests and a live server.
 */
class StageCurrentFileTest {
    @Test fun theRelativePathIsTheFileUnderTheServerFolder() {
        assertEquals("lib/a.py", repoRelativePath("/srv/app", "/srv/app/lib/a.py"))
        assertEquals("lib/a.py", repoRelativePath("/srv/app/", "/srv/app/lib/a.py"))
        assertEquals("file with spaces.py", repoRelativePath("/home/me/project", "/home/me/project/file with spaces.py"))
    }

    @Test fun aSiblingWithTheSamePrefixOrTheRootItselfIsOutside() {
        assertNull(repoRelativePath("/srv/app", "/srv/app2/lib/a.py"))
        assertNull(repoRelativePath("/srv/app", "/srv/app"))
        assertNull(repoRelativePath("", "/srv/app/a.py"))
        assertNull(repoRelativePath("/srv/app", ""))
        assertNull(repoRelativePath("/", "/a.py")) // "/" is the device root, not a server folder
    }

    @Test fun thePaletteRowsAndBindableIdsReachTheHelper() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Git: Stage Current File\", \"\") { gitStageCurrent(false) }"))
        assertTrue(act.contains("Cmd(\"Git: Unstage Current File\", \"\") { gitStageCurrent(true) }"))
        assertTrue(act.contains("\"git.stageCurrent\" to { gitStageCurrent(false) }"))
        assertTrue(act.contains("\"git.unstageCurrent\" to { gitStageCurrent(true) }"))
        val helper = Regex("private fun gitStageCurrent\\(unstage: Boolean\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("a local tab is refused with a message", helper.contains("say(\"git.stageCurrent\", \"This tab is not a server file\")"))
        assertTrue("a file outside the folder is refused with a message", helper.contains("say(\"git.stageCurrent\", \"This file is outside the server folder\")"))
        assertTrue("maps the server path through the pure rule", helper.contains("repoRelativePath(root, file)"))
        assertTrue("runs git through gitRun", helper.contains("gitRun("))
        assertTrue("stages by the relative path", helper.contains("git.stage(root, rel)"))
        assertTrue("unstages by the relative path", helper.contains("git.unstage(root, rel)"))
    }
}
