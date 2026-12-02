package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class RemoteStampTest {
    @Test fun sameSecondDifferentSizeIsDifferent() {
        assertNotEquals(RemoteStamp.of(1_700_000_000, 100), RemoteStamp.of(1_700_000_000, 101))
    }

    @Test fun differentSecondIsDifferent() {
        assertNotEquals(RemoteStamp.of(1_700_000_000, 100), RemoteStamp.of(1_700_000_001, 100))
    }

    @Test fun unchangedFileKeepsItsStamp() {
        assertEquals(RemoteStamp.of(1_700_000_000, 4096), RemoteStamp.of(1_700_000_000, 4096))
    }

    @Test fun stampIsNeverZeroSoItKeepsMeaningOfUnknown() {
        assertTrue(RemoteStamp.of(0, 0) > 0)
        assertTrue(RemoteStamp.of(1_700_000_000, Long.MAX_VALUE) > 0)
    }
}
