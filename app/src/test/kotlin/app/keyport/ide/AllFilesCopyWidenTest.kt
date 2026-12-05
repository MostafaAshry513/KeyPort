package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The palette label and the banner say what the grant unlocks (read and write shared storage), not only that the terminal needs it. */
class AllFilesCopyWidenTest {
    @Test fun paletteLabelSaysReadAndWriteSdcard() {
        val l = AllFilesAccess.PALETTE_LABEL
        assertEquals("Settings: Grant all-files access (read and write /sdcard, terminal and files)", l)
        assertTrue(l, l.contains("Grant all-files access"))
    }

    @Test fun paletteLabelDropsTheNarrowWording() {
        assertFalse(AllFilesAccess.PALETTE_LABEL, AllFilesAccess.PALETTE_LABEL.contains("(terminal reads /sdcard)"))
    }

    @Test fun bannerSaysReadAndWriteSharedStorage() {
        val b = AllFilesAccess.BANNER_TEXT
        assertEquals("Folders look empty: allow All files access to read and write shared storage.", b)
        assertTrue(b, b.startsWith("Folders look empty"))
    }

    @Test fun bannerDropsTheNarrowWording() {
        assertFalse(AllFilesAccess.BANNER_TEXT, AllFilesAccess.BANNER_TEXT.contains("the terminal needs All files access (permission)"))
    }

    @Test fun bannerLinkIsUnchangedAndNotInsideTheBannerText() {
        assertEquals("Allow all files access", AllFilesAccess.BANNER_LINK)
        assertFalse(AllFilesAccess.BANNER_TEXT.contains(AllFilesAccess.BANNER_LINK))
    }

    @Test fun bannerStaysOneRowLong() {
        assertTrue(AllFilesAccess.BANNER_TEXT.length <= 80)
    }
}
