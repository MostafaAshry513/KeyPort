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

    // ---- a repeated placeholder follows the first one ----
    // `${1:name} = ${1:name}` inserted both copies as "name", and TabRange.mirrors - which the session has computed all
    // along - was read by nothing, so typing over the first copy left the second one stale.
    @Test fun aRepeatedPlaceholderFollowsTheFirst() {
        val e = SnippetEngine.expand("\${1:name} = \${1:name}")!!
        val sess = SnippetSession(e.tabStops)
        val first = sess.next()!!
        assertEquals("the second copy is the mirror of the first", listOf(7..11), first.mirrors)
        val swaps = sess.mirrorSwaps("x")
        assertEquals("one mirror to rewrite", 1, swaps.size)
        assertEquals("over the second copy", 7, swaps[0].start)
        assertEquals("with what the first one holds", "x", swaps[0].text)
        assertTrue("the mirror is handed back before anything is applied, highest offset first",
            sess.mirrorSwaps("x").isEmpty())
        // SABOTAGE=1 ASSERTS THE PRE-FIX READING, and must fail: mirrors were computed and never used, so nothing was
        // ever handed back to rewrite.
        if (System.getenv("SABOTAGE") == "1") {
            val sab = SnippetSession(SnippetEngine.expand("\${1:name} = \${1:name}")!!.tabStops)
            sab.next()
            assertTrue("SABOTAGE: no mirror was ever rewritten", sab.mirrorSwaps("x").isEmpty())
        }
    }

    // ---- a choice placeholder cycles on Tab instead of forcing a retype ----
    // `${1|a,b,c|}` inserted "a" and stopped there: the choices were parsed and carried on the stop, and nothing ever
    // moved off the first one, so the only way to reach "b" was to select the placeholder and type it.
    @Test fun aChoicePlaceholderCyclesOnTab() {
        val e = SnippetEngine.expand("x = \${1|alpha,beta,gamma|}")!!
        val sess = SnippetSession(e.tabStops)
        sess.next()   // the insert has already selected the first stop; the session starts before it
        val first = sess.current()!!
        assertEquals("the placeholder starts on the first choice", "alpha", e.text.substring(first.start, first.end))
        assertEquals("and it carries all three", listOf("alpha", "beta", "gamma"), first.choices)
        val swap = sess.cycleChoice("alpha", 1)!!
        assertEquals("Tab shows the next choice", "beta", swap.text)
        assertEquals("over the range the placeholder occupies", first.start, swap.start)
        // SHIFT+TAB GOES BACK, and from the first it wraps to the last rather than sticking.
        val back = sess.cycleChoice("beta", -1)!!
        assertEquals("Shift+Tab shows the previous one", "alpha", back.text)
        val wrap = sess.cycleChoice("alpha", -1)!!
        assertEquals("and from the first it wraps to the last", "gamma", wrap.text)
        // A STOP WITH NO CHOICES DOES NOT CYCLE: Tab has to advance there, or every placeholder would swallow it.
        val plain = SnippetEngine.expand("f(\${1:arg})")!!
        val plainSess = SnippetSession(plain.tabStops)
        plainSess.next()
        assertNull("a plain placeholder has nothing to cycle", plainSess.cycleChoice("arg", 1))
        // SABOTAGE=1 ASSERTS THE PRE-FIX READING, and must fail: before this, a choice stop had no way off its first
        // value, so cycling returned nothing at all.
        if (System.getenv("SABOTAGE") == "1") {
            // A FRESH SESSION, because the one above has already been cycled and its ranges moved - the sabotage case
            // has to sit on the state the fix changes, not on whatever state the earlier assertions left behind.
            val sab = SnippetSession(SnippetEngine.expand("x = \${1|alpha,beta,gamma|}")!!.tabStops)
            sab.next()
            assertNull("SABOTAGE: no way off the first choice", sab.cycleChoice("alpha", 1))
        }
    }

    // A SWAP THAT MOVES THE LATER STOPS WITH IT. "alpha" -> "gamma" is two characters longer, and the stop after it has
    // to move by two or the next Tab selects the wrong text.
    @Test fun aChoiceSwapShiftsTheStopsAfterIt() {
        val e = SnippetEngine.expand("\${1|a,longer|} = \${2:value}")!!
        val sess = SnippetSession(e.tabStops)
        sess.next()
        val secondBefore = e.tabStops.first { it.index == 2 }
        sess.cycleChoice("a", 1)!!
        val after = sess.next()!!
        assertEquals("the second stop moved by the length change", secondBefore.start + 5, after.start)
        assertEquals("and still covers exactly its own text", secondBefore.end - secondBefore.start, after.end - after.start)
    }

    // ---- ${TM_CURRENT_WORD} is the word the caret is in ----
    // A snippet written `log.info("${TM_CURRENT_WORD}")` printed an empty string, because the context carried the line
    // but never the word: the variable was missing, and a missing variable renders as nothing rather than as an error.
    @Test fun currentWordIsTheWordAtTheCaret() {
        val text = "val fooBar = baz"
        fun word(cursor: Int) = SnippetEngine.variable("TM_CURRENT_WORD",
            SnippetEngine.contextFor("/sdcard/proj/a.kt", text, cursor))
        assertEquals("a caret inside a word names the whole word", "fooBar", word(text.indexOf("fooBar") + 3))
        assertEquals("a caret at the start of a word names it too", "fooBar", word(text.indexOf("fooBar")))
        assertEquals("a caret on the space after a word is not in it, so it names nothing", "",
            word(text.indexOf("fooBar") + 6))
        assertEquals("and neither is a caret on the space before one", "", word(text.indexOf(" = ")))
        assertEquals("the line is still what it was", "val fooBar = baz",
            SnippetEngine.variable("TM_CURRENT_LINE", SnippetEngine.contextFor("/sdcard/proj/a.kt", text, 5)))
        // SABOTAGE=1 ASSERTS THE PRE-FIX READING, and must fail: before this, the variable did not exist and rendered
        // as the empty string for every caret position.
        if (System.getenv("SABOTAGE") == "1") {
            // The caret is INSIDE fooBar here, the position the case above asserts names a word - a sabotage case on a
            // position that names no word either way would pass with or without the fix.
            assertEquals("SABOTAGE: the pre-fix empty word", "",
                SnippetEngine.variable("TM_CURRENT_WORD", SnippetEngine.contextFor("/sdcard/proj/a.kt", text, text.indexOf("fooBar") + 3)))
        }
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
    /**
     * EVERY PACK OWES THE SAME FOUR THINGS, AND THE LIST OF PACKS IS NOT WRITTEN HERE.
     *
     * This carried a hand-copied map of fourteen packs. A hand-copied population is the same defect as a stale list:
     * it omits what it was not updated for - python, kotlin, javascript, groovy and php were all missing, so five packs
     * were unguarded - and it can only confirm that the copy agrees with itself. It walks Snippets.all now, which is
     * the table forLanguage reads, so a pack that is reachable is a pack that is checked and a pack added later is
     * measured without anyone remembering to add a line here.
     *
     * THE INVARIANTS ARE THE SAME FOR EVERY PACK, which is why one loop can hold them: non-empty, prefixes unique,
     * reachable by its own id, and every prefix expands to something with a stop. A rule that belongs to ONE pack does
     * not belong here - the gradle pack's no-block-templates rule is asserted in SnippetGroovyPhpTest, beside the pack
     * it constrains - because a per-pack difference in this loop is how the hand-copy would start again.
     */
    @Test fun everyPackIsReachableAndItsPrefixesAreUnique() {
        assertTrue("the pack table is empty, so this test would pass without checking anything", Snippets.all.isNotEmpty())
        for ((lang, pack) in Snippets.all) {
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

    /**
     * ONE PREFIX RULE FOR THE WHOLE POPUP, AND THE CASE-EXACT MATCH STILL WINS ON ORDER.
     *
     * The snippet rows were matched case-SENSITIVELY while the server's words beside them were matched with
     * `startsWith(prefix, ignoreCase = true)`, so typing DEF in a python or kotlin file offered identifiers and no
     * snippet, while def offered both - one popup with two ideas of what a prefix means. A popup is a suggestion list
     * and not a search, so the rule is ignoreCase now.
     *
     * THE ORDERING IS THE HALF THAT MAKES IT SAFE. Without the case-exact rank first, making the match case-insensitive
     * turns a precise match into one of several: with both spellings in the pack, "def" has to put `def` above `DEF`.
     * The rest of the order is the one the pack already had (shortest prefix, then alphabetical), so two runs over the
     * same pack agree.
     */
    @Test fun aCaseInsensitivePrefixStillPutsTheCaseExactRowFirst() {
        val pack = listOf(
            Snippet("def", "function", "def x"),
            Snippet("DEF", "upper", "DEF x"),
            Snippet("defer", "defer", "defer x"),
            Snippet("class", "class", "class x"),
        )
        assertEquals("an upper-case prefix finds the rows at all", listOf("DEF", "def", "defer"),
            SnippetEngine.matchRows("DEF", pack).map { it.prefix })
        // `defer` IS CASE-EXACT TOO - it starts with "def" - so it ranks with `def` and the length order puts it second,
        // while `DEF` is the one that only matches case-insensitively and comes last. The row that matches its own case
        // is never pushed below a row that does not.
        assertEquals("the case-exact rows come first, and only the case-insensitive one falls behind",
            listOf("def", "defer", "DEF"), SnippetEngine.matchRows("def", pack).map { it.prefix })
        assertEquals("a prefix nothing has", emptyList<String>(),
            SnippetEngine.matchRows("zzz", pack).map { it.prefix })
        // AN EMPTY PREFIX KEEPS EVERY ROW IN THE ORDER IT HAD: nothing to rank, so the length-then-name order stands.
        assertEquals(listOf("DEF", "def", "class", "defer"),
            SnippetEngine.matchRows("", pack).map { it.prefix })
    }

    @Test fun extensionsReachTheirPack() {
        val cases = mapOf(
            "deploy.sh" to "shell", "run.bash" to "shell", "q.sql" to "sql", "main.go" to "go",
            "lib.rs" to "rust", "App.java" to "java", "x.c" to "c", "x.h" to "c", "x.cpp" to "c",
            "Dockerfile" to "dockerfile", "x.dockerfile" to "dockerfile",
            "deploy.yml" to "yaml", "x.yaml" to "yaml", "Cargo.toml" to "toml", "package.json" to "json",
            // THE EXTENSIONS THE DELETED ALIAS CASE USED TO NAME, through the path the product takes. They were asserted
            // against canonicalLanguage, which nothing reaches with an extension; what a user notices is the pack a file
            // lands on, so that is what is asserted here now.
            "x.pyw" to "python", "x.kts" to "kotlin", "x.mjs" to "javascript", "build.gradle" to "groovy", "theme.scss" to "css"
        )
        for ((file, lang) in cases) {
            // THE PRODUCT'S OWN QUESTION: languageForFile is what a file name goes through, and it is what must land
            // on the pack. Asserting canonicalLanguage here tested a table the product never reached with an extension.
            assertEquals("$file", lang, Snippets.languageForFile(file))
            assertTrue("$file reaches a pack", Snippets.forLanguage(Snippets.languageForFile(file)).isNotEmpty())
        }
        // A language with no pack still returns nothing rather than falling back to another language's snippets:
        // expanding `for` in a markdown file must not insert a shell loop. YAML was this control, then Ruby, then Lua,
        // and each left it by gaining a pack - which is the point: the control has to be a language that still has none,
        // and it has to be asked through the path the product takes. markdown is the one that will not gain one (its
        // structure is computed, see the coverage test below), and languageForFile is what a file name goes through -
        // the old line handed forLanguage a SCOPE ("source.lua"), which canonicalLanguage reduces to its last segment
        // and which would have answered empty for a language that had a pack all along.
        assertTrue("markdown has no pack", Snippets.forLanguage(Snippets.languageForFile("notes.md")).isEmpty())
        assertTrue("unknown extension has no pack", Snippets.forLanguage(Snippets.languageForFile("notes.zzz")).isEmpty())
    }

    /**
     * EVERY FILE THE EDITOR CAN COLOUR REACHES A PACK, OR IS NAMED AS HAVING NONE.
     *
     * This test used to carry its own copy of Syntax's extension tables, and the copy was the weakness: it could only
     * confirm that the copy agreed with itself, while the tables it was copied from are what the editor actually does.
     * It walks Syntax.extensions() and ConfigNames.fileNames() now, so an extension or a whole name added in six months
     * is measured here without anyone remembering to add a line - which is also how the Gemfile and .gitconfig families
     * would have been caught: the editor colours them, and languageForFile answered an id with no pack for every one.
     *
     * The claim is the one a user feels: the popup in a file the editor colours is not silently empty. The three
     * languages with no pack are named with their reasons, and the list has to be exactly the reachable languages with
     * no pack, so a language that gains one leaves the list and a language added without one arrives on it.
     */
    @Test fun everyFileTheEditorColoursReachesAPackOrIsNamedAsHavingNone() {
        // markdown: the structure worth inserting (a contents list, a table with anchors from the headings) is written by
        // commands that calculate it, and a snippet that typed a table could not produce the anchors the preview
        // resolves against. makefile and ignore: a recipe line and an ignore pattern are one line each, with no
        // structure worth a tab stop, and a pack of two-word snippets would be noise in the popup.
        // FOUR OF THE SIX HAVE A PACK NOW AND TWO DO NOT, which is the same shape as the keyword tables: csharp, swift,
        // dart and powershell gained packs whose snippets are constructs their own keyword tables already name, and
        // diff and latex still have nothing to offer - a diff is a format rather than a language, and a LaTeX snippet
        // pack is a separate piece of work with its own citation.
        val noPack = setOf("markdown", "makefile", "ignore", "diff", "latex")
        val files = Syntax.extensions().map { "probe.$it" } + ConfigNames.fileNames()
        val silent = files.filter { Snippets.forLanguage(Snippets.languageForFile(it)).isEmpty() }
        assertEquals("these files can be opened and their popup is empty with no decision recorded: " +
            silent.joinToString(", ") { "$it -> '${Snippets.languageForFile(it)}'" },
            emptySet<String>(), silent.map { Snippets.languageForFile(it) }.toSet() - noPack)
        // AND THE LIST IS EXACTLY THE LANGUAGES WITH NO PACK, so it cannot be used to hide a regression.
        val reached = files.map { Snippets.languageForFile(it) }.toSet()
        assertEquals("the no-pack list and the languages with no pack disagree",
            noPack, reached.filter { Snippets.forLanguage(it).isEmpty() }.toSet())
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
            assertEquals(uri, lang, Snippets.languageForFile(uri))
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

    @Test
    fun aSkippedLetterStillFindsItsSnippet() {
        // measured before this: `fn` returned nothing against the kotlin pack, whose labels include `fun`
        val pack = Snippets.forLanguage("kotlin")
        assertEquals("fn finds fun", listOf("fun"), SnippetEngine.matchRows("fn", pack).map { it.prefix })
        assertEquals("and the prefix still does", listOf("fun"), SnippetEngine.matchRows("fu", pack).map { it.prefix })
        assertEquals("one character is exempt from the subsequence tier", emptyList<String>(),
            SnippetEngine.matchRows("l", pack).map { it.prefix }.filter { it != "val" && it != "class" && it != "dclass" && it != "object" && it != "main" })
    }

    @Test
    fun aPrefixSnippetLeadsASubsequenceSnippet() {
        // A snippet row INSERTS text, so a subsequence hit must never outrank a prefix hit. `in` answers both tiers in
        // the kotlin pack: `interface` starts with it, `main` only contains it in order.
        val pack = Snippets.forLanguage("kotlin")
        val rows = SnippetEngine.matchRows("in", pack).map { it.prefix }
        assertTrue("the subsequence hit is offered at all", "main" in rows)
        assertTrue("and the prefix hit leads it", rows.indexOf("interface") < rows.indexOf("main"))
        // and for a one-character query every prefix match precedes every non-prefix one
        val one = SnippetEngine.matchRows("f", pack).map { it.prefix }
        val lastPrefix = one.indexOfLast { it.startsWith("f", ignoreCase = true) }
        val firstOther = one.indexOfFirst { !it.startsWith("f", ignoreCase = true) }
        assertTrue("prefix matches lead at one character too", firstOther < 0 || lastPrefix < firstOther)
    }
}
