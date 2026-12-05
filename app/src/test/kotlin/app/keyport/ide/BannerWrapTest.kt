package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** On a phone-width window the all-files banner wraps to two lines so the whole sentence shows beside its link. */
class BannerWrapTest {
    @Test fun phonePortraitWrapsToTwoLines() {
        assertEquals(2, AllFilesAccess.bannerMaxLines(360))
        assertEquals(2, AllFilesAccess.bannerMaxLines(599))
    }

    @Test fun wideWindowsKeepOneLine() {
        assertEquals(1, AllFilesAccess.bannerMaxLines(600))
        assertEquals(1, AllFilesAccess.bannerMaxLines(922))
    }
}
