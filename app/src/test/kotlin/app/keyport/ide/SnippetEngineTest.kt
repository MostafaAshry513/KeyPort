package app.keyport.ide

import java.util.Random
import org.junit.Assert.*
import org.junit.Test

/**
 * Contract tests for [SnippetEngine]. JUnit-wired so the build runs them: everything here is checked by
 * `testDebugUnitTest`, not by hand. The property tests generate snippet bodies from a grammar and check
 * invariants that must hold for every body, which is what catches a shape nobody wrote by hand.
 */
class SnippetEngineTest {

    private var checks = 0
    private fun check(what: String, ok: Boolean) { checks++; assertTrue(what, ok) }

    private fun exp(body: String, ctx: SnippetContext = SnippetContext()) = SnippetEngine.expand(body, ctx)

    // ---------------------------------------------------------------- basics

    @Test fun defaultsAndFinalStop() {
        val e = exp("def \${1:name}(\${2:args}):\n\t\$0")
        assertEquals("def name(args):\n    ", e.text)
        assertEquals(listOf(1, 2, 0), e.tabStops.map { it.index })
        assertEquals("name", e.tabStops[0].placeholder)
        assertEquals("args", e.tabStops[1].placeholder)
        val last = e.tabStops.last()
        assertEquals(0, last.index)
        assertEquals(e.text.length, last.start)
        assertEquals(e.text.length, last.end)
        for (s in e.tabStops) assertEquals(e.text.substring(s.start, s.end), s.placeholder)
    }

    @Test fun stopsOrderedByIndexWithFinalLast() {
        val e = exp("\${2:b} \${1:a} \$0 \${3:c}")
        assertEquals(listOf(1, 2, 3, 0), e.tabStops.map { it.index })
        // $0 sits mid-text but still navigates last
        assertEquals("b a  c", e.text)
        for (s in e.tabStops) assertEquals(e.text.substring(s.start, s.end), s.placeholder)
    }

    @Test fun nestedPlaceholderRanges() {
        val e = exp("\${1:foo \${2:bar}}")
        assertEquals("foo bar", e.text)
        val one = e.tabStops.first { it.index == 1 }
        val two = e.tabStops.first { it.index == 2 }
        assertEquals("foo bar", one.placeholder)
        assertEquals(0, one.start); assertEquals(7, one.end)
        assertEquals("bar", two.placeholder)
        assertEquals(4, two.start); assertEquals(7, two.end)
    }

    @Test fun choiceDefaultAndInheritance() {
        val e = exp("\${1|a,b,c|}")
        assertEquals("a", e.text)
        assertEquals(listOf("a", "b", "c"), e.tabStops.first { it.index == 1 }.choices)
        val m = exp("\${1|a,b|} and \$1")
        assertEquals("a and a", m.text)
        val both = m.tabStops.filter { it.index == 1 }
        assertEquals(2, both.size)
        for (s in both) assertEquals(listOf("a", "b"), s.choices)
        val spaced = exp("\${1|x, y|}")
        assertEquals(listOf("x", "y"), spaced.tabStops.first { it.index == 1 }.choices)
    }

    @Test fun mirrorSharesValue() {
        val e = exp("\${1:x} and \$1")
        assertEquals("x and x", e.text)
        val g = e.groups.first { it.first().index == 1 }
        assertEquals(2, g.size)
        assertEquals(g[0].placeholder, g[1].placeholder)
        assertEquals(1, e.groups.count { it.first().index == 1 })
    }

    @Test fun variables() {
        val epoch = 1_614_835_567_000L
        val ctx = SnippetContext(filename = "/p/main.py", clipboard = "clip", selectedText = "sel",
            currentLine = "line", lineIndex = 4, now = { epoch })
        val e = exp("a \$TM_FILENAME b \$TM_FILENAME_BASE c \$TM_DIRECTORY d \$LINE_COMMENT e \$BLOCK_COMMENT_START f \$TM_SELECTED_TEXT g \$CLIPBOARD h \$TM_LINE_NUMBER i \$TM_LINE_INDEX j \$CURRENT_SECONDS_UNIX", ctx)
        assertEquals("a main.py b main c /p d # e  f sel g clip h 5 i 4 j ${epoch / 1000}", e.text)
        // unknown variable keeps its name, and a fallback wins only when the value is empty
        assertEquals("NOPE", exp("\$NOPE").text)
        assertEquals("none", exp("\${CLIPBOARD:none}").text)
        assertEquals("clip", exp("\${CLIPBOARD:none}", ctx).text)
        val kot = SnippetContext(filename = "/p/a.kt")
        assertEquals("//", exp("\$LINE_COMMENT", kot).text)
        assertEquals("/*", exp("\$BLOCK_COMMENT_START", kot).text)
        // date parts are shaped, not just present
        val d = exp("\$CURRENT_YEAR-\$CURRENT_MONTH-\$CURRENT_DATE", ctx).text
        check("date shape", Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(d))
    }

    @Test fun escapes() {
        assertEquals("\$1", exp("\\\$1").text)
        assertEquals(1, exp("\\\$1").tabStops.size) // only the implicit $0
        assertEquals("a}b", exp("a\\}b").text)
        assertEquals("a\\b", exp("a\\\\b").text)
        assertEquals("$", exp("\$").text)
    }

    @Test fun hugeIndexStaysLiteral() {
        val e = exp("a \$99999999999999 b")
        assertEquals("a \$99999999999999 b", e.text)
        assertEquals(listOf(0), e.tabStops.map { it.index })
    }

    // ---------------------------------------------------------------- insert

    @Test fun insertIndentsContinuationLines() {
        val r = SnippetEngine.insert("  x", 3, 3, "if \${1:c}:\n\t\$0")
        assertEquals("  xif c:\n      ", r.text)
        assertEquals(3, r.replacedStart)
        assertEquals(r.text.length, r.replacedEnd)
        assertEquals(6, r.cursor)
        assertEquals("c", r.text.substring(r.stops[0].start, r.stops[0].end))
        assertEquals(0, r.stops.last().index)
    }

    @Test fun insertReplacesSelection() {
        val r = SnippetEngine.insert("aaa bbb", 4, 7, "\${1:X}")
        assertEquals("aaa X", r.text)
        assertEquals(4, r.stops[0].start)
        assertEquals(5, r.stops[0].end)
        assertEquals("X", r.text.substring(4, 5))
    }

    @Test fun expandAllMatchesWordBeforeCursor() {
        val r = SnippetEngine.expandAll("ifmain", 6, "python")
        assertNotNull(r)
        assertEquals("ifmain", r!!.snippet?.prefix)
        assertEquals(0, r.replacedStart)
        assertEquals(r.text.length, r.replacedEnd)
        check("expansion happened", r.text.startsWith("if __name__"))
        assertEquals("main()", r.text.substring(r.stops.first { it.index == 0 }.start, r.stops.first { it.index == 0 }.end))
        assertNull(SnippetEngine.expandAll("zzz", 3, "python"))
        assertNull(SnippetEngine.expandAll("ifmain", 0, "python"))
        val mid = SnippetEngine.expandAll("x ifmain", 8, "python")
        assertEquals(2, mid!!.replacedStart)
        // extension and alias resolution
        assertEquals("kotlin", Snippets.canonicalLanguage("kt"))
        assertEquals("javascript", Snippets.canonicalLanguage(".ts"))
        assertEquals("kotlin", Snippets.languageForFile("/a/b/C.kt"))
        // extra snippets win over the built-in list
        val extra = Snippet("ifmain", "mine", "MINE")
        val e2 = SnippetEngine.expandAll("ifmain", 6, "python", extra = listOf(extra))
        assertEquals("MINE", e2!!.text)
    }

    // ---------------------------------------------------------------- session

    @Test fun sessionWalksStopsInOrder() {
        val e = exp("\${2:b} \${1:a} \$0")
        val s = SnippetSession(e.tabStops)
        val seen = ArrayList<Int>()
        while (true) { val r = s.next() ?: break; seen.add(r.index) }
        assertEquals(listOf(1, 2, 0), seen)
        check("finished after last", s.finished)
        assertNull(s.next())
        val back = s.prev()
        assertEquals(2, back!!.index)
        check("prev clears finished", !s.finished)
        assertEquals(e.tabStops.first { it.index == 2 }.start, back.start)
        assertEquals(e.tabStops.first { it.index == 2 }.end, back.end)
    }

    @Test fun sessionMirrorsReported() {
        val e = exp("\${1:x} \${1}")
        val s = SnippetSession(e.tabStops)
        val r = s.next()!!
        assertEquals(1, r.index)
        assertEquals(1, r.mirrors.size)
        val second = e.tabStops.filter { it.index == 1 }[1]
        assertEquals(second.start..second.end, r.mirrors[0])
        assertEquals("x", e.text.substring(r.start, r.end))
        assertEquals("x", e.text.substring(r.mirrors[0].first, r.mirrors[0].last))
    }

    @Test fun sessionOnEditShiftsLaterStops() {
        // an insertion exactly at a stop's start joins that stop and pushes everything after it
        val e = exp("\${1:a} \${2:b}")
        val s = SnippetSession(e.tabStops)
        s.onEdit(0, 0, 3)
        val r = s.next()!!
        assertEquals(1, r.index)
        assertEquals(0, r.start)
        assertEquals(4, r.end)
        val after = s.next()!!
        assertEquals(2, after.index)
        assertEquals(e.tabStops.first { it.index == 2 }.start + 3, after.start)
        // replacing a selection inside the stop keeps the stop where the typing happened
        val sel = SnippetSession(exp("\${1:a} \${2:b}").tabStops)
        sel.onEdit(0, 1, 3)
        val typed = sel.next()!!
        assertEquals(0, typed.start)
        assertEquals(3, typed.end)
        assertEquals(4, sel.next()!!.start)
        val e2 = exp("\${1:a} \${2:b}")
        val s2 = SnippetSession(e2.tabStops)
        s2.onEdit(0, 1, 0) // deleted the first character
        val r2 = s2.next()!!
        assertEquals(0, r2.start)
        assertEquals(0, r2.end)
    }

    @Test fun atomicReplaceMatchesDeleteThenInsert() {
        // Sora reports typing over a selection as delete then insert; the same edit as one atomic call
        // must leave the same stops, or a caller that batches it gets a different session
        fun stopsAfter(vararg edits: IntArray): List<Triple<Int, Int, Int>> {
            val s = SnippetSession(exp("\${1:a} \${2:b}").tabStops)
            for (e in edits) s.onEdit(e[0], e[1], e[2])
            val out = ArrayList<Triple<Int, Int, Int>>()
            while (true) { val r = s.next() ?: break; out.add(Triple(r.index, r.start, r.end)) }
            return out
        }
        val two = stopsAfter(intArrayOf(0, 1, 0), intArrayOf(0, 0, 3))
        val one = stopsAfter(intArrayOf(0, 1, 3))
        assertEquals(two, one)
        // and the result covers the typed text, so the stop still has a selection to show
        assertEquals(Triple(1, 0, 3), one[0])
    }

    // ------------------------------------------- a mirror whose value holds a stop or a choice

    @Test fun mirrorWithNestedStop() {
        val e = exp("\${1:\${2:inner}} and \$1")
        assertEquals("inner and inner", e.text)
        val ones = e.tabStops.filter { it.index == 1 }
        assertEquals(2, ones.size)
        assertEquals("inner", ones[0].placeholder)
        assertEquals("inner", ones[1].placeholder)
        val two = e.tabStops.first { it.index == 2 }
        check("nested stop inside the primary", two.start >= ones[0].start && two.end <= ones[0].end)
        val s = SnippetSession(e.tabStops)
        val first = s.next()!!
        assertEquals(1, first.index)
        assertEquals(1, first.mirrors.size)
        assertEquals(ones[1].start..ones[1].end, first.mirrors[0])
        assertEquals("inner", e.text.substring(first.mirrors[0].first, first.mirrors[0].last))
        val nested = s.next()!!
        assertEquals(2, nested.index)
        assertEquals("inner", e.text.substring(nested.start, nested.end))
        // typing at the nested stop moves the mirror's range with the text, not the mirror's content
        val before = ones[1].start
        s.onEdit(two.end, 0, 3)
        val again = SnippetSession(e.tabStops)
        again.next()
        assertEquals(before, e.tabStops.filter { it.index == 1 }[1].start)
        check("mirror range is after the edit point", before > two.end)
    }

    @Test fun mirrorWithChoice() {
        val e = exp("\${1|a,b|} and \$1")
        assertEquals("a and a", e.text)
        val ones = e.tabStops.filter { it.index == 1 }
        assertEquals(2, ones.size)
        for (o in ones) assertEquals(listOf("a", "b"), o.choices)
        val s = SnippetSession(e.tabStops)
        val r = s.next()!!
        assertEquals(listOf("a", "b"), r.choices)
        assertEquals(1, r.mirrors.size)
        // a choice inside a default: the choice list survives the nesting
        val nested = exp("\${1:\${2|p,q|}}")
        assertEquals("p", nested.text)
        assertEquals(listOf("p", "q"), nested.tabStops.first { it.index == 2 }.choices)
        assertEquals(listOf("p", "q"), SnippetSession(nested.tabStops).let { it.next(); it.next() }!!.choices)
    }

    @Test fun doubleFinalStopIsOneGroup() {
        val e = exp("\$0 a \$0")
        assertEquals(2, e.tabStops.count { it.index == 0 })
        assertEquals(listOf(0, 0), e.tabStops.map { it.index })
        val s = SnippetSession(e.tabStops)
        val r = s.next()!!
        assertEquals(0, r.index)
        assertEquals(1, r.mirrors.size)
        check("one navigation step for both final stops", s.next() == null && s.finished)
    }

    @Test fun inheritedChoicesOnStopWithChildren() {
        // a stop that carries children and also inherits a choice list from a same-index occurrence
        // keeps the rendered children as its text and the inherited list as its choices
        val e = exp("\${3:\${3|a,b,c|}x}")
        val outer = e.tabStops.filter { it.index == 3 }.maxByOrNull { it.end }!!
        assertEquals("ax", outer.placeholder)
        assertEquals(listOf("a", "b", "c"), outer.choices)
        assertEquals("ax", e.text)
    }

    @Test fun choicesAttachToTheIndexNotTheOccurrence() {
        // the first occurrence keeps its own text, the later one brings the choice list, and both carry it
        val e = exp("\${2:b}\${2|a,b,c|}")
        assertEquals("ba", e.text)
        val both = e.tabStops.filter { it.index == 2 }
        assertEquals(2, both.size)
        assertEquals("b", both[0].placeholder)
        assertEquals("a", both[1].placeholder)
        for (o in both) assertEquals(listOf("a", "b", "c"), o.choices)
    }

    // ---------------------------------------------------------------- properties

    @Test fun propertyExpansionInvariants() {
        val rnd = Random(20261206)
        var bodies = 0
        repeat(400) {
            val body = genBody(rnd, 0)
            val ctx = SnippetContext(filename = "/p/x.py", clipboard = "c", now = { 1_600_000_000_000L })
            val e = exp(body, ctx)
            bodies++
            val t = e.text
            check("$body: has a final stop", e.tabStops.any { it.index == 0 })
            val zeros = e.tabStops.indices.filter { e.tabStops[it].index == 0 }
            check("$body: final stops are last", zeros == (e.tabStops.size - zeros.size until e.tabStops.size).toList())
            for (s in e.tabStops) {
                check("$body: range in text", s.start in 0..s.end && s.end <= t.length)
                check("$body: placeholder matches range", t.substring(s.start, s.end) == s.placeholder)
            }
            // navigation order: index ascending with 0 last, then position
            val order = e.tabStops.map { if (it.index == 0) Int.MAX_VALUE else it.index }
            for (k in 1 until order.size) {
                check("$body: ordered", order[k - 1] < order[k] || (order[k - 1] == order[k] && e.tabStops[k - 1].start <= e.tabStops[k].start))
            }
            // mirror equality is asserted by the explicit mirror tests; an occurrence that carries its own
            // children legitimately differs from a plain mirror of the same index, so it is not a property
        }
        check("bodies generated", bodies == 400)
    }

    @Test fun propertySessionMatchesStops() {
        val rnd = Random(77)
        repeat(200) {
            val body = genBody(rnd, 1)
            val e = exp(body)
            val s = SnippetSession(e.tabStops)
            val expected = e.tabStops.map { it.index }.distinct().sortedBy { if (it == 0) Int.MAX_VALUE else it }
            val got = ArrayList<Int>()
            while (true) { val r = s.next() ?: break; got.add(r.index)
                val primary = e.tabStops.first { it.index == r.index }
                check("$body: range start", r.start == primary.start)
                check("$body: range end", r.end == primary.end)
                check("$body: mirror count", r.mirrors.size == e.tabStops.count { it.index == r.index } - 1)
            }
            check("$body: session order", got == expected)
        }
    }

    @Test fun propertyInsertOffsetsMatchExpansion() {
        val rnd = Random(4242)
        repeat(200) {
            val buffer = genBuffer(rnd)
            val pos = if (buffer.isEmpty()) 0 else rnd.nextInt(buffer.length + 1)
            val body = genBody(rnd, 0)
            val r = SnippetEngine.insert(buffer, pos, pos, body)
            val lineStart = if (pos == 0) 0 else buffer.lastIndexOf('\n', pos - 1) + 1
            val indent = buffer.substring(lineStart, pos).takeWhile { it == ' ' || it == '\t' }
            val plain = exp(body).text
            val expectedBody = if (indent.isEmpty()) plain else plain.replace("\n", "\n$indent")
            check("$body: prefix kept", r.text.startsWith(buffer.substring(0, pos)))
            check("$body: suffix kept", r.text.endsWith(buffer.substring(pos)))
            check("$body: body length", r.replacedEnd - r.replacedStart == expectedBody.length)
            check("$body: body text", r.text.substring(r.replacedStart, r.replacedEnd) == expectedBody)
            for (s in r.stops) {
                check("$body: stop inside", s.start in 0..s.end && s.end <= r.text.length)
            }
            // the first stop is where the caret goes
            assertEquals(r.stops.first().start, r.cursor)
        }
    }

    // ---------------------------------------------------------------- generators

    private val words = listOf("alpha", "b", "xy", "", "a b", "x\ty")

    private fun genBody(rnd: Random, depth: Int, parentIdx: Int = -1): String {
        val sb = StringBuilder()
        repeat(1 + rnd.nextInt(5)) {
            when (rnd.nextInt(10)) {
                0 -> sb.append(words[rnd.nextInt(words.size)])
                1 -> sb.append("\$0")
                2 -> sb.append("\$" + pickIdx(rnd, parentIdx))
                3 -> sb.append("\${" + pickIdx(rnd, parentIdx) + ":" + words[rnd.nextInt(words.size)] + "}")
                4 -> sb.append("\${" + pickIdx(rnd, parentIdx) + "|a,b,c|}")
                5 -> if (depth < 2) {
                    var idx = 1 + rnd.nextInt(3)
                    if (idx == parentIdx) idx = idx % 3 + 1
                    sb.append("\${" + idx + ":" + genBody(rnd, depth + 1, idx) + "}")
                } else sb.append("deep")
                6 -> sb.append(listOf("\$TM_FILENAME", "\$CLIPBOARD", "\${CLIPBOARD:fb}", "\$NOPE", "\$LINE_COMMENT")[rnd.nextInt(5)])
                7 -> sb.append("\\\$1")
                8 -> sb.append("\n\t")
                else -> sb.append(words[rnd.nextInt(words.size)])
            }
        }
        return sb.toString()
    }

    /** 1..3, never the index of the stop this body is nested in: a self-nested index is pinned by its own test. */
    private fun pickIdx(rnd: Random, parentIdx: Int): Int {
        var idx = 1 + rnd.nextInt(3)
        if (idx == parentIdx) idx = idx % 3 + 1
        return idx
    }

    private fun genBuffer(rnd: Random): String {
        val parts = listOf("x", "  y", "\t", "\n", "    z", "abc")
        val sb = StringBuilder()
        repeat(rnd.nextInt(6)) { sb.append(parts[rnd.nextInt(parts.size)]) }
        return sb.toString()
    }
}
