package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The save guard, decided from the file's own bytes instead of from a stamp the app does not control.
 *
 * Why it changed: run 47760415002 refused PY4C twice, and the numbers in the refusals say the app's baseline was
 * never a witness of its own write. The read taken immediately after the write returned the value recorded BEFORE it
 * (recordedMtime == wroteMtime to the millisecond), and 22 s later the same row reported a stamp 48 s and 57 s
 * further on with no write by anyone. The provider's stamp sits on a constant +7200 s offset (the device's timezone)
 * across all 18 save lines of that run, so the values were comparable and the arithmetic fine - the read-back was
 * stale. Asking "does the file still hold what I last saw?" is answered by the file, and no stamp can make it stale.
 *
 * What this file proves is the decision and the store that carries the baseline across a restart. What it does NOT
 * prove is the Activity wiring - the Ctrl+S path, the toast and the second-press overwrite are the device row PY4C's
 * business, and this file is not a substitute for it.
 */
class SaveGuardTest {

    private fun tmp(): File = File.createTempFile("keyport-save-guard", ".txt").also { it.deleteOnExit() }

    private fun write(f: File, bytes: ByteArray) { f.outputStream().use { it.write(bytes) } }

    private fun verdictFor(f: File, hash: String?, size: Int, mtime: Long): ExternalChange.Verdict {
        val now = f.readBytes()
        return ExternalChange.decide(hash, size, mtime, ContentHash.of(now), now.size, f.lastModified())
    }

    @Test fun theSameBytesAreNotAConflict() {
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 10L))
        // the stamp moved and the bytes did not: still not a conflict, which is the whole point of deciding on bytes
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 99L))
    }

    @Test fun differentBytesAreAConflict() {
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 10L, "bb", 2, 10L))
        // the stamp did NOT move and the bytes did: the bytes decide, because a provider can leave the stamp alone
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 10L, "bb", 2, 10L))
    }

    @Test fun aSizeChangeAloneIsAConflict() {
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 10L, "aa", 3, 10L))
    }

    @Test fun aFileThatGrewPastTheWindowIsAConflictEvenThoughTheWindowIsTheSame() {
        // THE OVER-CAP TAB. Its hash and size are of the first window, so an edit past that window leaves both unchanged
        // and the guard said SAVE: the next Ctrl+S wrote over someone else's change. The file's length is the one reading
        // a truncated tab can take that covers the part it does not show.
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 10L, 4096L, 8192L))
        // and the other way round: a file that shrank below the window is a change too, not a save
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 10L, 8192L, 4096L))
    }

    @Test fun anUnchangedFileStillSavesWhenTheLengthIsKnown() {
        // THE ARM THAT CATCHES A WALL. A length baseline read at the wrong moment, or compared after the write, refuses
        // every save; both refusing arms above still pass in that world. This one does not.
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 10L, 4096L, 4096L))
    }

    @Test fun anUnknownLengthFallsBackToTheHashRuleUnchanged() {
        // a tab restored from a store written before the length existed, or a provider that hides its size
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 10L, 0L, 0L))
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide("aa", 2, 10L, "aa", 2, 10L, 4096L, 0L))
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 10L, "bb", 2, 10L, 0L, 0L))
    }

    @Test fun anUnknownHashWithAStampThatMovedIsAsk() {
        // neither side can be vouched for: the store predates the hash, the read failed, or the tab is remote
        assertEquals(ExternalChange.Verdict.ASK, ExternalChange.decide(null, 0, 10L, "bb", 2, 11L))
        assertEquals(ExternalChange.Verdict.ASK, ExternalChange.decide("aa", 2, 10L, null, 0, 11L))
    }

    @Test fun anUnknownHashWithTheSameStampSaves() {
        // two stamps that agree are evidence the file did not move, and a tab restored from a store written before the
        // hash existed must not refuse its first save on a provider that stamps its files
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide(null, 0, 10L, "bb", 2, 10L))
    }

    @Test fun aGuardThatCannotTellRefusesRatherThanSaving() {
        // NEITHER SIDE VOUCHED FOR AND NO STAMP TO FALL BACK ON. The guard cannot tell whether the file moved, and it
        // used to answer SAVE - the one answer a data-loss path must not guess. This is the state a no-baseline tab on
        // a file:// uri is in: shared storage reports no DocumentsContract stamp, so there was nothing to compare and
        // the save went through over whatever was there.
        assertEquals(ExternalChange.Verdict.UNVOUCHED, ExternalChange.decide(null, 0, 0L, "bb", 2, 0L))
        assertEquals(ExternalChange.Verdict.UNVOUCHED, ExternalChange.decide(null, 0, 0L, null, 0, 0L))
        // one stamp unknown is the same state: there is still nothing to compare
        assertEquals(ExternalChange.Verdict.UNVOUCHED, ExternalChange.decide(null, 0, 10L, "bb", 2, 0L))
        assertEquals(ExternalChange.Verdict.UNVOUCHED, ExternalChange.decide(null, 0, 0L, "bb", 2, 10L))
        // and it is not the same answer as "the bytes differ": the toast and the log say which of the two it is
        assertNotEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide(null, 0, 0L, "bb", 2, 0L))
        // a known hash on either side still decides on the bytes, whatever the stamps say
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide("aa", 2, 0L, "aa", 2, 0L))
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide("aa", 2, 0L, "bb", 2, 0L))
    }

    /**
     * ONLY SAVE AS MAY ADOPT A BASELINE.
     *
     * `adoptBaseline` skips the external-change guard, and a bypass that anyone can reach for in a hurry is the way a
     * guard stops guarding: one call site today, a second one the first time a save misbehaves. So the flag is written
     * once, inside one function whose name says what it is, and that function is called from the Save As result
     * callback and nowhere else. This is a source check, like KeymapDispatchTest: it cannot see behaviour, it can see
     * that the only way to skip the guard is the path the user confirmed in the picker.
     */
    @Test fun onlySaveAsMayAdoptABaseline() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val flags = Regex("adoptBaseline\\s*=\\s*true").findAll(src).toList()
        assertEquals("adoptBaseline = true must appear exactly once in the tree", 1, flags.size)
        val fn = src.indexOf("private fun writeNewTarget")
        assertTrue("writeNewTarget is missing: the adopt path must have a name", fn >= 0)
        val fnEnd = src.indexOf("private fun write(", fn)
        assertTrue("writeNewTarget does not sit immediately before write()", fnEnd > fn)
        assertTrue("the only adoptBaseline = true is outside writeNewTarget", flags[0].range.first in fn until fnEnd)
        val calls = Regex("writeNewTarget\\(doc\\)").findAll(src).toList()
        assertEquals("writeNewTarget must be called exactly once", 1, calls.size)
        val saveAs = src.indexOf("private val saveAsLauncher")
        val next = src.indexOf("private fun handleViewIntent")
        assertTrue("saveAsLauncher and handleViewIntent must both be found", saveAs >= 0 && next > saveAs)
        assertTrue("writeNewTarget is called outside the Save As result callback",
            calls[0].range.first in saveAs until next)
    }

    @Test fun theHashIsOfTheBytesAndNotOfTheText() {
        val plain = "x=1\n".toByteArray()
        val withBom = byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()) + plain
        assertNotEquals(ContentHash.of(plain), ContentHash.of(withBom))
        assertEquals(ContentHash.of(plain), ContentHash.of("x=1\n".toByteArray()))
    }

    @Test fun theMetaCarriesTheHashAcrossARestart() {
        val back = HotStore.metaDecode(HotStore.metaEncode(mapOf("t" to HotStore.Meta(11L, 22L, null, "UTF-8", false, "abc123", 7))))["t"]
        assertEquals("abc123", back?.hash)
        assertEquals(7, back?.size)
        assertEquals(11L, back?.diskMtime)
    }

    @Test fun aStoreWrittenBeforeTheHashHasNoHashRatherThanTheFilesOwn() {
        // six fields, the shape every meta written before this change has: unknown, never "the file as it is now"
        val back = HotStore.metaDecode("t\t11\t22\t\t\t0")["t"]
        assertNull(back?.hash)
        assertEquals(0, back?.size)
        assertEquals(11L, back?.diskMtime)
    }

    @Test fun twoSavesWithARestartBetweenThemSaveAndAnExternalEditRefuses() {
        val f = tmp()
        val v1 = "greet x3\n".toByteArray()
        write(f, v1)
        var hash: String? = ContentHash.of(v1)
        var size = v1.size
        var mtime = f.lastModified()

        // restart: only what the store keeps survives, so the baseline comes back through the real encoder
        val meta = HotStore.metaDecode(HotStore.metaEncode(mapOf("t" to HotStore.Meta(mtime, 0L, null, null, false, hash, size))))["t"]!!
        hash = meta.hash; size = meta.size; mtime = meta.diskMtime

        // save 2, with nothing else touching the file: it must save
        assertEquals(ExternalChange.Verdict.SAVE, verdictFor(f, hash, size, mtime))

        // an external edit, then a save: it must refuse, whatever the provider did with the stamp
        write(f, "greet x0 welcome x3\n".toByteArray())
        assertEquals(ExternalChange.Verdict.REFUSE, verdictFor(f, hash, size, mtime))

        // the second press overwrites: after it the baseline is the bytes that were written
        write(f, v1)
        val after = ContentHash.of(f.readBytes())
        assertEquals(ExternalChange.Verdict.SAVE, verdictFor(f, after, f.length().toInt(), f.lastModified()))
    }
}
