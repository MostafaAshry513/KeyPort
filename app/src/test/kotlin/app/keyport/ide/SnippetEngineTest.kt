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
            "dockerfile" to Snippets.dockerfile, "yaml" to Snippets.yaml,
            "toml" to Snippets.toml, "json" to Snippets.json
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
            "Dockerfile" to "dockerfile", "x.dockerfile" to "dockerfile",
            "deploy.yml" to "yaml", "x.yaml" to "yaml", "Cargo.toml" to "toml", "package.json" to "json"
        )
        for ((file, lang) in cases) {
            assertEquals("$file", lang, Snippets.canonicalLanguage(file))
            assertTrue("$file reaches a pack", Snippets.forLanguage(Snippets.languageForFile(file)).isNotEmpty())
        }
        // A language with no pack still returns nothing rather than falling back to another language's snippets:
        // expanding `for` in a Ruby file must not insert a shell loop. (YAML used to be the example here; it has a pack
        // of its own now, so the control is a language that still has none.)
        assertTrue("ruby has no pack", Snippets.forLanguage("source.ruby").isEmpty())
        assertTrue("unknown extension has no pack", Snippets.forLanguage(Snippets.languageForFile("notes.zzz")).isEmpty())
    }

    // ---- the snippet variables get the file they are expanded in ----
    @Test fun variablesExpandToTheFileTheyAreIn() {
        val text = "#!/bin/sh\n# \n"
        val cursor = text.length
        val ctx = SnippetEngine.contextFor("/sdcard/proj/scripts/deploy.sh", text, cursor)
        val e = SnippetEngine.expand("# \${TM_FILENAME} in \${TM_DIRECTORY} from \${TM_FILEPATH}", ctx)
        assertEquals("# deploy.sh in /sdcard/proj/scripts from /sdcard/proj/scripts/deploy.sh", e.text)
        // the line the caret sits on, and its 1-based number
        val e2 = SnippetEngine.expand("\${TM_LINE_NUMBER}:\${TM_CURRENT_LINE}", ctx)
        assertEquals("3:", e2.text)
    }

    @Test fun anUntitledBufferSaysSoRatherThanLookingBroken() {
        // an untitled tab is the common case on a phone: it has a name the app gave it and no path at all
        val ctx = SnippetEngine.contextFor("Untitled", "x = 1\n", 5)
        assertEquals("Untitled|", SnippetEngine.expand("\${TM_FILENAME}|\${TM_DIRECTORY}", ctx).text)
        // and a buffer with no name at all expands to nothing rather than to the word null
        val bare = SnippetEngine.contextFor(null, "x = 1\n", 5)
        assertEquals("|", SnippetEngine.expand("\${TM_FILENAME}|\${TM_DIRECTORY}", bare).text)
    }

    @Test fun aSelectionExpandsAndItsAbsenceIsADifferentEmpty() {
        val text = "print(hello)\n"
        val withSel = SnippetEngine.contextFor("a.py", text, text.length, selection = 6..10)
        assertEquals("hello", SnippetEngine.expand("\${TM_SELECTED_TEXT}", withSel).text)
        // an empty selection expands to "" - and so does an empty variable, so this test is what separates
        // "the user selected nothing" from "the caller never filled the field"
        val noSel = SnippetEngine.contextFor("a.py", text, text.length)
        assertEquals("", SnippetEngine.expand("\${TM_SELECTED_TEXT}", noSel).text)
        assertEquals("", SnippetEngine.expand("\${CLIPBOARD}", noSel).text)
        // a zero-width selection is no selection, not the empty string at that offset
        assertEquals("", SnippetEngine.expand("\${TM_SELECTED_TEXT}", SnippetEngine.contextFor("a.py", text, 3, selection = 3..2)).text)
    }

    // ---- the remote path derives its pack from the file's extension, not the server's languageId ----
    @Test fun aUriReachesTheSamePackAsTheSameFileLocally() {
        // RemoteCompletion passes the document uri, so a full file:// URI has to resolve to the same pack a
        // local path does. If it did not, a .ts over ssh would offer a different set of snippets from the same
        // .ts opened locally - the popup defect one layer down.
        for ((uri, lang) in mapOf(
            "file:///sdcard/proj/app.ts" to "javascript",
            "file:///home/qa/foo.ts" to "javascript",
            "file:///home/qa/deploy.sh" to "shell",
            "file:///home/qa/q.sql" to "sql",
            "file:///sdcard/x/main.go" to "go"
        )) {
            assertEquals(uri, lang, Snippets.canonicalLanguage(uri))
            assertEquals("$uri reaches the $lang pack", Snippets.forLanguage(lang), Snippets.forLanguage(Snippets.languageForFile(uri)))
        }
    }

    // ---- the popup merge: snippets beside the server's words, each text once ----
    @Test fun aSnippetAndTheWordItSharesComeOutAsOneRow() {
        // THE CONTRACT CHANGED HERE, deliberately. This case used to assert that completionRows returned the server's
        // words as rows too ("snippet first, then the server's words in its order"). Both callers publish their own
        // words first, so that contract made every jedi and tsserver name appear TWICE in the popup - once with its
        // kind and once as a plain-text row detailed "snippet: ". The assertion was describing the defect. Words are an
        // input now, and what comes back is the snippet rows plus the labels the caller must not add again.
        val plan = SnippetEngine.publishPlan("if", "shell", listOf("if", "ifconfig", "IFS"))
        assertEquals("only the snippet is a row", listOf("if"), plan.rows.map { it.label })
        assertEquals("and the caller is told to skip its own copy of that word", setOf("if"), plan.covered)
        assertFalse("a word the pack does not have is not covered", "ifconfig" in plan.covered)
    }

    @Test fun theMergeFiltersCapsAndSaysNothingWhenNothingMatches() {
        assertEquals("a prefix nothing has", emptyList<String>(), SnippetEngine.publishPlan("qqq", "shell", listOf("zzzebra")).rows.map { it.label })
        // a word is never a row now, whatever it starts with - the caller holds it already
        assertTrue(SnippetEngine.publishPlan("st", "go", listOf("String")).rows.none { it.label == "String" })
        // the cap applies to the snippet rows: the kotlin pack has twelve and a cap of five keeps five, shortest first
        val capped = SnippetEngine.publishPlan("", "kotlin", emptyList(), max = 5)
        assertEquals(5, capped.rows.size)
        assertEquals("if", capped.rows.first().label)
        assertEquals("the shell pack has one snippet for 'if', whatever the server returns", 1, SnippetEngine.publishPlan("if", "shell", (1..80).map { "ifx$it" }).rows.size)
        // the go pack's "struct" snippet covers a server word of the same name
        assertEquals("a word the pack also has is covered", setOf("struct"), SnippetEngine.publishPlan("st", "go", listOf("struct")).covered)
        assertTrue(SnippetEngine.publishPlan("st", "go", listOf("struct")).rows.any { it.label == "struct" })
    }

    @Test fun aSnippetRowInsertsItsDefaultsAndNeverItsPlaceholders() {
        val rows = SnippetEngine.completionRows("match", "rust", emptyList())
        val row = rows.first { it.label == "match" } as SnippetEngine.SnippetRow
        assertEquals("match", row.label)
        assertTrue("the row keeps the body with its stops for a session: ${row.body}", row.body.contains("\${"))
        assertFalse("the plain text has no placeholder left: ${row.plain}", row.plain.contains("\${"))
        assertFalse("and no bare stop either: ${row.plain}", Regex("\\$\\d").containsMatchIn(row.plain))
        assertEquals("placeholders become their defaults", "match value {\n\tpattern => todo!(),\n}", SnippetEngine.plainBody("match \${1:value} {\n\t\${2:pattern} => \${0:todo!()},\n}"))
        assertEquals("choices become their first choice", "x = a", SnippetEngine.plainBody("x = \${1|a,b|}"))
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
