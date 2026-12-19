package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * F15, the part that is pure logic: `def`+Tab expands, Tab/Shift+Tab move between the stops, the
 * session ends at $0, and the stops follow the typing.
 *
 * Esc and the tab-switch cancel are the editor's (MainActivity:2073 clears the session on Esc, and the
 * editor update clears it when the doc under the pane changes); the rows that assert those two run on a
 * device, not here.
 */
class SnippetEngineTest {
    private fun sel(text: String, r: TabRange?) = if (r == null) null else text.substring(r.start, r.end)

    // ---- `def`+Tab expands ----
    @Test fun defExpands() {
        val e = SnippetEngine.expandAll("def", 3, "python")!!
        assertEquals("def name(args):\n    \"\"\"doc\"\"\"\n    pass", e.text.substring(e.replacedStart, e.replacedEnd))
        assertEquals("name", e.text.substring(e.stops[0].start, e.stops[0].end))
        assertTrue("a python def has at least four stops, got ${e.stops.size}", e.stops.size >= 4)
        assertEquals("the final stop is last in navigation order", 0, e.stops.last().index)
        assertEquals("the cursor lands on the first stop", e.stops[0].start, e.cursor)
        assertEquals("and the first stop is selected", e.stops[0].end, e.selectionEnd)
    }

    // A word that is not a snippet prefix must not expand, or every Tab would rewrite the buffer.
    @Test fun nonPrefixDoesNotExpand() {
        assertNull(SnippetEngine.expandAll("defx", 4, "python"))
        assertNull(SnippetEngine.expandAll("  ", 2, "python"))
        assertNull("def is not a kotlin prefix", SnippetEngine.expandAll("def", 3, "kotlin"))
    }

    // ---- Tab / Shift+Tab move between the stops ----
    @Test fun tabWalksForwardAndShiftTabWalksBack() {
        val x = SnippetEngine.expand("def \${1:name}(\${2:args}):\n\t\${3:\"\"\"\${4:doc}\"\"\"}\n\t\${0:pass}")
        val t = x.text
        val s = SnippetSession(x.tabStops)
        assertNull("a session starts before the first stop", s.current())
        assertEquals("name", sel(t, s.next()))
        assertEquals("args", sel(t, s.next()))
        assertEquals("\"\"\"doc\"\"\"", sel(t, s.next()))
        assertEquals("Shift+Tab returns to the previous stop", "args", sel(t, s.prev()))
        assertEquals("Tab goes forward again", "\"\"\"doc\"\"\"", sel(t, s.next()))
        s.prev(); s.prev()
        assertEquals("Shift+Tab at the first stop stays on it", "name", sel(t, s.prev()))
        assertFalse("a session sitting on the first stop is not finished", s.finished)
    }

    // ---- the session ends at the final stop, and the editor clears it on the null ----
    @Test fun finalStopEndsTheSession() {
        val e = SnippetEngine.expand("for \${1:item} in \${2:items}:\n\t\${0:pass}")
        val s = SnippetSession(e.tabStops)
        s.next(); s.next()
        assertEquals("the final stop is selected", "pass", sel(e.text, s.next()))
        assertTrue("reaching the final stop finishes the session", s.finished)
        assertNull("Tab past the end returns null, which is what clears the session", s.next())
        assertEquals("Shift+Tab from the end walks back to the previous stop", "items", sel(e.text, s.prev()))
        assertFalse("walking back revives the session", s.finished)
    }

    // ---- stops follow the typing ----
    @Test fun typingShiftsTheStopsAfterIt() {
        val e = SnippetEngine.expand("f(\${1:a}, \${2:b})\$0")
        val s = SnippetSession(e.tabStops)
        val a = s.next()!!
        val bBefore = e.tabStops.first { it.index == 2 }
        // the user types two characters inside stop 1: replace [a.start, a.end) with "xy"
        s.onEdit(a.start, a.end - a.start, 2)
        val bAfter = s.next()!!
        assertEquals("a stop after the edit moved by the typed length minus what it replaced", 2 - (a.end - a.start), bAfter.start - bBefore.start)
    }

    // ---- the packs for the languages the editor highlights but had no snippets for ----
    @Test fun everyPackIsReachableAndItsPrefixesAreUnique() {
        val packs = mapOf(
            "shell" to Snippets.shell, "sql" to Snippets.sql, "go" to Snippets.go,
            "rust" to Snippets.rust, "java" to Snippets.java, "c" to Snippets.c,
            "dockerfile" to Snippets.dockerfile
        )
        for ((lang, pack) in packs) {
            assertTrue("$lang has a pack", pack.isNotEmpty())
            assertEquals("$lang: prefixes are unique, or expandAll's firstOrNull picks one at random",
                pack.size, pack.map { it.prefix }.distinct().size)
            assertTrue("$lang: forLanguage returns the pack", Snippets.forLanguage(lang) === pack)
            for (sn in pack) {
                val typed = sn.prefix
                val e = SnippetEngine.expandAll(typed, typed.length, lang)
                assertTrue("$lang: '$typed' expands", e != null)
                assertTrue("$lang: '$typed' expands to something with a stop", e!!.stops.isNotEmpty())
            }
        }
    }

    @Test fun extensionsReachTheirPack() {
        val cases = mapOf(
            "deploy.sh" to "shell", "run.bash" to "shell", "q.sql" to "sql", "main.go" to "go",
            "lib.rs" to "rust", "App.java" to "java", "x.c" to "c", "x.h" to "c", "x.cpp" to "c",
            "Dockerfile" to "dockerfile", "x.dockerfile" to "dockerfile"
        )
        for ((file, lang) in cases) {
            assertEquals("$file", lang, Snippets.canonicalLanguage(file))
            assertTrue("$file reaches a pack", Snippets.forLanguage(Snippets.languageForFile(file)).isNotEmpty())
        }
        // A language with no pack still returns nothing rather than falling back to another language's snippets:
        // expanding `for` in a YAML file must not insert a shell loop.
        assertTrue("yaml has no pack", Snippets.forLanguage("source.yaml").isEmpty())
        assertTrue("unknown extension has no pack", Snippets.forLanguage(Snippets.languageForFile("notes.zzz")).isEmpty())
    }

    // ---- insert() re-indents continuation lines and maps the stops through that indentation ----
    @Test fun insertKeepsIndentAndStops() {
        val src = "class A:\n    x = 1\n"
        val at = 13   // just past the four spaces of the caret line's indent
        val ins = SnippetEngine.insert(src, at, at, "for \${1:i} in \${2:xs}:\n\t\${0:pass}")
        assertEquals("continuation lines carry the caret line's indent plus the snippet's own tab",
            "for i in xs:\n        pass", ins.text.substring(ins.replacedStart, ins.replacedEnd))
        assertEquals("the first stop is still on 'i'", "i", ins.text.substring(ins.cursor, ins.selectionEnd))
        assertTrue("every stop points inside the inserted body, stops: ${ins.stops}",
            ins.stops.all { it.start >= ins.replacedStart && it.end <= ins.replacedEnd })
    }
}
