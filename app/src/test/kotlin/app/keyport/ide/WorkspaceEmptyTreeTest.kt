package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * WHAT AN EMPTY TREE SAYS (FO-OPEN, 28 Dec 2026). A folder with nothing in it and a listing that failed drew the same blank
 * panel, so the row could not tell them apart and reded on a build where the project had been adopted. The message is a pure
 * function, so both branches are asserted here without a ContentResolver.
 */
class WorkspaceEmptyTreeTest {
    @Test fun aFolderThatIsReallyEmptySaysSo() {
        assertEquals("This folder is empty.", Workspace.emptyTreeMessage(0))
    }

    @Test fun aFailedListingNamesTheFailureAndTheCount() {
        val msg = Workspace.emptyTreeMessage(3)
        assertTrue("the message names the failure: $msg", msg.contains("Could not list this folder"))
        assertTrue("the message names the count: $msg", msg.contains("3"))
        assertTrue("the message names the way out: $msg", msg.contains("Ctrl+Shift+O"))
    }
}
