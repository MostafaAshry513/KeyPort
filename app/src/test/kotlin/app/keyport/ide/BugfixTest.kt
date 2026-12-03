package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class BugfixTest {
    @Test fun hugeLineNumberDoesNotCrash() {
        val r = Tasks.errorLocations(listOf("server.js:1764700000000", "File \"a.py\", line 99999999999", "x.ts(99999999999,99999999999)"))
        assertTrue(r.isEmpty())
    }

    @Test fun normalErrorLocationStillFound() {
        val r = Tasks.errorLocations(listOf("app/main.py:12:3: boom"))
        assertEquals(1, r.size); assertEquals(12, r[0].line)
    }

    @Test fun hugeHunkHeaderDoesNotCrash() {
        assertTrue(GitParse.parseHunks("@@ -1 +99999999999 @@").isEmpty())
        assertEquals(1, GitParse.parseHunks("@@ -1 +2 @@").size)
    }

    @Test fun literalReplaceKeepsBackslashes() {
        val o = SearchOpts(regex = false)
        val re = ProjectReplace.compile("PATH", o)
        val (out, n) = ProjectReplace.replaceAll("PATH", re, "C:\\temp\\new", o)!!
        assertEquals(1, n); assertEquals("C:\\temp\\new", out)
    }

    @Test fun literalReplaceKeepsDollar() {
        val o = SearchOpts(regex = false)
        val re = ProjectReplace.compile("x", o)
        assertEquals("\$1", ProjectReplace.replaceAll("x", re, "\$1", o)!!.first)
    }

    @Test fun regexReplaceStillExpands() {
        val o = SearchOpts(regex = true)
        val re = ProjectReplace.compile("(a)(b)", o)
        assertEquals("b\ta", ProjectReplace.replaceAll("ab", re, "\$2\\t\$1", o)!!.first)
    }
}

class HotMetaTest {
    @Test fun metaRoundTrip() {
        val m = mapOf("a" to HotStore.Meta(5L, 0L, null), "b" to HotStore.Meta(0L, 9L, "/srv/x y/z.py"))
        assertEquals(m, HotStore.metaDecode(HotStore.metaEncode(m)))
    }
    @Test fun metaIgnoresGarbage() = assertTrue(HotStore.metaDecode("junk\n\t\n").isEmpty())
    @Test fun orderKeepsOldPositions() {
        val keys = listOf("u1", "hot1", "u2")
        val got = listOf("hot1", "u2", "u1", "new").sortedBy { HotStore.orderOf(keys, it) }
        assertEquals(listOf("u1", "hot1", "u2", "new"), got)
    }
}

class IndentStyleTest {
    private fun with(size: Int, spaces: Boolean, f: () -> Unit) {
        val os = IndentStyle.tabSize; val oi = IndentStyle.insertSpaces
        IndentStyle.tabSize = size; IndentStyle.insertSpaces = spaces
        try { f() } finally { IndentStyle.tabSize = os; IndentStyle.insertSpaces = oi }
    }
    @Test fun spacesUnitFollowsTabSize() = with(2, true) { assertEquals("  ", IndentStyle.unit) }
    @Test fun tabUnitWhenSpacesOff() = with(4, false) { assertEquals("\t", IndentStyle.unit) }
    @Test fun deltaIndentUsesUnitWidth() {
        with(2, true) { assertEquals(2, IndentCaret.delta("x", false)) }
        with(4, false) { assertEquals(1, IndentCaret.delta("x", false)) }
        with(4, true) { assertEquals(0, IndentCaret.delta("", false)) }
    }
    @Test fun outdentRemovesTabOrSpaces() {
        with(2, true) { assertEquals(2, IndentStyle.outdentChars("    x")); assertEquals(1, IndentStyle.outdentChars(" x")); assertEquals(1, IndentStyle.outdentChars("\tx")) }
    }
    @Test fun tabSizeClamped() = with(99, true) { assertEquals(16, IndentStyle.unit.length) }
}

class InPlaceFallbackTest {
    private class Ops2(val permission: Boolean) : AtomicUpload.Ops {
        val files = HashMap<String, String>()
        override fun put(path: String, bytes: ByteArray) { if (path.contains(".kptmp.")) throw java.io.IOException("denied"); files[path] = String(bytes) }
        override fun rename(from: String, to: String) { files[to] = files.remove(from)!! }
        override fun remove(path: String) { files.remove(path) }
        override fun exists(path: String) = files.containsKey(path)
        override fun canWriteInPlace(e: Exception) = permission
    }
    @Test fun writableFileInReadOnlyFolderIsWrittenInPlace() {
        val o = Ops2(true); o.files["/a.py"] = "OLD"
        AtomicUpload.write(o, "/a.py", "NEW".toByteArray(), "s")
        assertEquals("NEW", o.files["/a.py"])
    }
    @Test fun otherFailuresNeverOverwriteInPlace() {
        val o = Ops2(false); o.files["/a.py"] = "OLD"
        try { AtomicUpload.write(o, "/a.py", "NEW".toByteArray(), "s"); fail() } catch (_: java.io.IOException) {}
        assertEquals("OLD", o.files["/a.py"])
    }
}

class SnippetHugeNumberTest {
    @Test fun dollarWithHugeNumberStaysLiteral() {
        val e = SnippetEngine.expand("a \$99999999999999 b")
        assertTrue(e.text.contains("\$99999999999999"))
    }
    @Test fun bracedHugeNumberDoesNotCrash() {
        SnippetEngine.expand("x \${99999999999999:def} y")
        SnippetEngine.expand("x \${99999999999999} y")
    }
    @Test fun normalStopsStillWork() {
        val e = SnippetEngine.expand("for \$1 in \${2:items}: \$0")
        assertTrue(e.text.contains("items"))
    }
}
