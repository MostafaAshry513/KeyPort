package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PersistTest {
    private fun dir() = java.nio.file.Files.createTempDirectory("hot").toFile()
    private fun e(id: String, uri: String, name: String, text: String) = HotStore.Entry(id, uri, name, text)

    @Test fun roundTripKeepsTextAndUri() {
        val d = dir()
        HotStore.save(d, listOf(e("a", "-", "untitled.txt", "hi\n\tthere"), e("b", "content://x/1", "main.py", "print(1)")))
        val l = HotStore.load(d)
        assertEquals(listOf("a", "b"), l.map { it.id })
        assertEquals("hi\n\tthere", l[0].text)
        assertEquals("content://x/1", l[1].uri)
    }

    @Test fun reorderingTabsKeepsEachTextWithItsFile() {
        val d = dir()
        HotStore.save(d, listOf(e("a", "content://x/a", "a.py", "AAA"), e("b", "content://x/b", "b.py", "BBB")))
        HotStore.save(d, listOf(e("b", "content://x/b", "b.py", "BBB2"), e("a", "content://x/a", "a.py", "AAA")))
        val m = HotStore.load(d).associate { it.uri to it.text }
        assertEquals("AAA", m["content://x/a"]); assertEquals("BBB2", m["content://x/b"])
    }

    @Test fun savedOrClosedTabCopyIsRemovedButOthersStay() {
        val d = dir()
        HotStore.save(d, listOf(e("a", "-", "u1", "1"), e("b", "-", "u2", "2")))
        HotStore.save(d, listOf(e("b", "-", "u2", "2")))
        assertFalse(File(d, "a.txt").exists())
        assertEquals(listOf("b"), HotStore.load(d).map { it.id })
    }

    @Test fun unavailableFilesCopyIsNotDroppedBySaving() {
        // The activity keeps the restored tab (uri retained, dirty), so the next hot save writes it again.
        val d = dir()
        HotStore.save(d, listOf(e("g", "content://gone/1", "gone.py", "my work")))
        val back = HotStore.load(d)
        HotStore.save(d, back)
        assertEquals("my work", HotStore.load(d).single().text)
    }

    @Test fun halfWrittenManifestTmpFromAKillIsIgnored() {
        val d = dir()
        HotStore.save(d, listOf(e("a", "-", "u", "keep me")))
        File(d, "manifest.tsv.tmp").writeText("garbage-without-tabs")
        File(d, "zzz.txt.tmp").writeText("partial")
        assertEquals("keep me", HotStore.load(d).single().text)
        HotStore.save(d, listOf(e("a", "-", "u", "keep me")))
        assertFalse(File(d, "zzz.txt.tmp").exists())
    }

    @Test fun legacyPositionIndexedCopiesStillRestore() {
        val d = dir()
        File(d, "0.txt").writeText("old text")
        val l = HotStore.load(d, "-\tuntitled.txt")
        assertEquals("old text", l.single().text)
        assertEquals("untitled.txt", l.single().name)
    }

    @Test fun saveVerifyDetectsTruncation() {
        val w = "abc".toByteArray()
        assertTrue(SaveVerify.matches(w, "abc".toByteArray()))
        assertFalse(SaveVerify.matches(w, "ab".toByteArray()))
        assertFalse(SaveVerify.matches(w, ByteArray(0)))
        assertFalse(SaveVerify.matches(w, null))
    }

    @Test fun viewIntentBeforeRestoreIsHeldThenOpenedOnce() {
        val q = ViewIntentQueue()
        assertNull(q.offer("content://doc/1"))
        assertEquals("content://doc/1", q.onRestored())
        assertNull(q.onRestored())
    }

    @Test fun viewIntentAfterRestoreOpensImmediately() {
        val q = ViewIntentQueue()
        assertNull(q.onRestored())
        assertEquals("content://doc/2", q.offer("content://doc/2"))
    }

    @Test fun lastViewIntentWinsWhileRestoring() {
        val q = ViewIntentQueue()
        q.offer("content://doc/1"); q.offer("content://doc/2")
        assertEquals("content://doc/2", q.onRestored())
    }
}

class AtomicUploadTest {
    private class Fake(val failPut: Boolean = false, val renameFailsIfExists: Boolean = false) : AtomicUpload.Ops {
        val files = HashMap<String, String>()
        override fun put(path: String, bytes: ByteArray) {
            if (failPut) { files[path] = String(bytes).take(2); throw java.io.IOException("connection lost") }
            files[path] = String(bytes)
        }
        override fun rename(from: String, to: String) {
            if (renameFailsIfExists && files.containsKey(to)) throw java.io.IOException("exists")
            files[to] = files.remove(from)!!
        }
        override fun remove(path: String) { files.remove(path) }
        override fun exists(path: String) = files.containsKey(path)
    }

    @Test fun interruptedUploadLeavesTheOriginalIntactAndNoTempBehind() {
        val f = Fake(failPut = true); f.files["/a.py"] = "ORIGINAL"
        try { AtomicUpload.write(f, "/a.py", "NEW CONTENT".toByteArray(), "s"); throw AssertionError("should fail") } catch (_: java.io.IOException) {}
        assertEquals(mapOf("/a.py" to "ORIGINAL"), f.files)
    }

    @Test fun successReplacesTheTarget() {
        val f = Fake(); f.files["/a.py"] = "ORIGINAL"
        AtomicUpload.write(f, "/a.py", "NEW".toByteArray(), "s")
        assertEquals(mapOf("/a.py" to "NEW"), f.files)
    }

    @Test fun renameThatRefusesToOverwriteFallsBackWithoutLosingData() {
        val f = Fake(renameFailsIfExists = true); f.files["/a.py"] = "ORIGINAL"
        AtomicUpload.write(f, "/a.py", "NEW".toByteArray(), "s")
        assertEquals(mapOf("/a.py" to "NEW"), f.files)
    }

    @Test fun newFileWorks() {
        val f = Fake(); AtomicUpload.write(f, "/n.py", "x".toByteArray(), "s")
        assertEquals(mapOf("/n.py" to "x"), f.files)
    }

    @Test fun externalChangeRule() {
        assertTrue(ExternalChange.conflict(1000, 2000))
        assertFalse(ExternalChange.conflict(1000, 1000))
        assertFalse("unknown recorded time never blocks", ExternalChange.conflict(0, 2000))
        assertFalse("provider without modified time never blocks", ExternalChange.conflict(1000, 0))
    }
}

class FreshTest {
    @Test fun appliesWhenTextIsUnchanged() { assertEquals("ok", Fresh.ifUnchanged("a", "a") { "ok" }) }
    @Test fun skipsWhenUserTypedMeanwhile() {
        var ran = false
        assertNull(Fresh.ifUnchanged("a", "ab") { ran = true })
        assertFalse(ran)
    }
}
