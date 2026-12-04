package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The all-files prompt must say what the grant covers: read AND write across shared storage, with the Android/data limit. */
class AllFilesPromptCopyTest {
    private val m = AllFilesAccess.ASK_MESSAGE

    @Test fun saysReadAndWriteAcrossSharedStorage() {
        assertTrue(m, m.contains("read and write"))
        assertTrue(m, m.contains("shared storage"))
    }

    @Test fun keepsThePrivateFolderLimit() {
        assertTrue(m, m.contains("Android/data"))
    }

    @Test fun noLongerClaimsOnlyTheProjectFolderIsRead() {
        assertFalse(m, m.contains("read and run the files in your /sdcard project folder"))
    }

    @Test fun stillPointsToSettings() {
        assertTrue(m, m.contains("Settings"))
    }

    @Test fun saysDecliningLeavesThePickedFolderWorking() {
        assertTrue(m, m.contains("If you decline, KeyPort keeps working in the folder you picked"))
    }
}
