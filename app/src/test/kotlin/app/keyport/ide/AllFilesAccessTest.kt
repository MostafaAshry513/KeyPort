package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The terminal reads /sdcard only with all-files access: ask once when a shared-storage folder is picked. */
class AllFilesAccessTest {
    @Test fun asksWhenFolderOnSharedStorageAndNotGranted() =
        assertTrue(AllFilesAccess.shouldAsk(sdk = 34, granted = false, fsPath = "/storage/emulated/0/Proj", alreadyAsked = false))
    @Test fun silentWhenGranted() =
        assertEquals(false, AllFilesAccess.shouldAsk(34, true, "/storage/emulated/0/Proj", false))
    @Test fun silentWhenAlreadyAsked() =
        assertEquals(false, AllFilesAccess.shouldAsk(34, false, "/storage/emulated/0/Proj", true))
    @Test fun silentWhenFolderNotOnSharedStorage() =
        assertEquals(false, AllFilesAccess.shouldAsk(34, false, null, false))
    @Test fun silentBeforeAndroid11() =
        assertEquals(false, AllFilesAccess.shouldAsk(29, false, "/storage/emulated/0/Proj", false))
    @Test fun manifestDeclaresPermission() {
        val m = java.io.File("src/main/AndroidManifest.xml").readText()
        assertTrue(m.contains("android.permission.MANAGE_EXTERNAL_STORAGE"))
    }
    @Test fun bannerOnlyWhenSharedStorageFolderOpenAndNotGranted() {
        assertTrue(AllFilesAccess.needsBanner(34, false, "/storage/emulated/0/Proj"))
        assertEquals(false, AllFilesAccess.needsBanner(34, false, null))
        assertEquals(false, AllFilesAccess.needsBanner(34, true, "/storage/emulated/0/Proj"))
        assertEquals(false, AllFilesAccess.needsBanner(29, false, "/storage/emulated/0/Proj"))
    }

    @Test fun asksWhenThePickedFolderCouldNotBeRead() =
        assertTrue(AllFilesAccess.shouldAskUnreadable(34, false, true, true, false))
    @Test fun silentWhenThePickedFolderReadFine() =
        assertEquals(false, AllFilesAccess.shouldAskUnreadable(34, false, true, false, false))
    @Test fun silentWhenNoFolderWasPicked() =
        assertEquals(false, AllFilesAccess.shouldAskUnreadable(34, false, false, true, false))
    @Test fun silentWhenAlreadyAskedForTheUnreadableFolder() =
        assertEquals(false, AllFilesAccess.shouldAskUnreadable(34, false, true, true, true))
    @Test fun bannerStaysForAnUnreadableFolderAfterADeclinedPrompt() {
        assertTrue(AllFilesAccess.needsBannerUnreadable(34, false, true, true))
        assertEquals(false, AllFilesAccess.needsBannerUnreadable(34, true, true, true))
        assertEquals(false, AllFilesAccess.needsBannerUnreadable(29, false, true, true))
        assertEquals(false, AllFilesAccess.needsBannerUnreadable(34, false, true, false))
    }

    @Test fun bannerHidesWhileKeyboardIsUp() {
        val p = "/storage/emulated/0/Proj"
        assertEquals(true, AllFilesAccess.bannerVisible(34, false, p, false))
        assertEquals(false, AllFilesAccess.bannerVisible(34, false, p, true))
        assertEquals(false, AllFilesAccess.bannerVisible(34, true, p, false))
        assertEquals(false, AllFilesAccess.bannerVisible(34, false, null, false))
    }
}
