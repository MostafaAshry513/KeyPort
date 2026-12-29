package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Path to document id, which is the half of the SAF read that needs no device.
 *
 * THE CONTROLS ARE THE POINT. A function that answered "primary:" for everything would pass the root case and the prefix
 * case; the assertions that a normal path is NOT the root id, and that a climbing path is refused, are what make the
 * table mean something.
 */
class SafPathTest {
    @Test fun theVolumeRootHasAnEmptyRelativePath() {
        assertEquals("", SafPath.relOnShared("/storage/emulated/0"))
    }

    @Test fun theSdcardAliasIsTheSameVolume() {
        assertEquals("Documents/KpFlow", SafPath.relOnShared("/sdcard/Documents/KpFlow"))
    }

    @Test fun aTrailingSlashIsNotPartOfTheName() {
        assertEquals("Documents/KpFlow", SafPath.relOnShared("/storage/emulated/0/Documents/KpFlow/"))
    }

    @Test fun aPathOffTheVolumeIsRefused() {
        assertNull(SafPath.relOnShared("/data/local/tmp/x"))
    }

    /** CONTROL: a path that climbs would name a document outside the granted tree. */
    @Test fun aPathThatClimbsIsRefused() {
        assertNull(SafPath.relOnShared("/storage/emulated/0/Documents/../secret"))
    }

    @Test fun anEmptySegmentIsRefused() {
        assertNull(SafPath.relOnShared("/storage/emulated/0/Documents//x"))
    }

    @Test fun theRootIdIsTheVolume() {
        assertEquals("primary:", SafPath.docId("/sdcard"))
    }

    @Test fun aFileIdIsTheVolumePrefixAndThePath() {
        assertEquals("primary:Documents/KpFlow/src/x.kt", SafPath.docId("/storage/emulated/0/Documents/KpFlow/src/x.kt"))
    }

    @Test fun anOffVolumePathHasNoId() {
        assertNull(SafPath.docId("/data/local/tmp/x"))
    }

    /** CONTROL: the root id is not what a normal path answers, so a function that returned it always would fail here. */
    @Test fun aNormalPathIsNotTheRootId() {
        assertNotEquals("primary:", SafPath.docId("/sdcard/Documents"))
    }
}
