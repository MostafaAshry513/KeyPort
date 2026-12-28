package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

import java.util.Random

/**
 * Differential test for the inline-scanner memoisation: the parser that shipped at 726b28c (kept as a
 * fixture in mdold/) against the current one, on the same corpus, asserting the parse is *identical*,
 * not merely that neither throws.
 *
 * A cache in a parser is only safe if it cannot change an answer. Fuzz tests prove nothing crashed;
 * this proves the output did not move. The memo is keyed on the string being scanned and validated by
 * identity (`memoCur?.takeIf { it.s === s }`), which is exactly the kind of key that can silently
 * collide, so the corpus includes strings that share prefixes, content and delimiter runs.
 *
 * Trailing spaces at line ends are stripped from the corpus before parsing, because that behaviour is
 * the separate hard-break fix and would otherwise show up as a false difference here.
 *
 * Plain JVM, no junit. Run: MarkdownMemoDiffTest.main
 */
object MarkdownMemoDiffTest {
    private var pass = 0
    private var fail = 0

    /**
     * HOW MANY CASES THIS FILE ACTUALLY RAN.
     *
     * The JUnit class above asserts that the failures are zero, and that alone cannot tell a suite that passed from a
     * suite whose cases stopped being called: a `run()` that returns 0 after three cases is a green build. This counts
     * the calls, so a case deleted, commented out or skipped by an early `return` moves a number that is asserted
     * against a literal - which is the only way a count can notice its own population shrinking.
     */
    var ran = 0
        private set
    private fun check(name: String, cond: Boolean, info: () -> String = { "" }) {
        ran++
        if (cond) pass++ else { fail++; println("FAIL: $name ${info()}") }
    }

    // ---------------------------------------------------------------- canonical rendering

    private fun canon(blocks: List<MdBlock>): String = blocks.joinToString(",") { b ->
        when (b) {
            is MdBlock.Heading -> "H${b.level}(${spans(b.spans)})"
            is MdBlock.Paragraph -> "P(${spans(b.spans)})"
            is MdBlock.CodeBlock -> "C(${esc(b.language ?: "")}|${esc(b.code)}|${b.fenced})"
            is MdBlock.BlockQuote -> "Q(${canon(b.blocks)})"
            is MdBlock.ListBlock -> "L(${b.ordered},${b.start},${b.tight}," +
                b.items.joinToString(",") { "I(${it.checked},${canon(it.blocks)})" } + ")"
            is MdBlock.Table -> "T(${b.header.joinToString(",") { spans(it) }}|" +
                b.align.joinToString(",") + "|" +
                b.rows.joinToString(",") { r -> r.joinToString(",") { spans(it) } } + ")"
            is MdBlock.ThematicBreak -> "HR"
        }
    }

    private fun spans(l: List<MdSpan>): String = "[" + l.joinToString(",") { s ->
        when (s) {
            is MdSpan.Text -> "T(${esc(s.text)})"
            is MdSpan.Bold -> "B(${spans(s.children)})"
            is MdSpan.Italic -> "I(${spans(s.children)})"
            is MdSpan.Strike -> "S(${spans(s.children)})"
            is MdSpan.Code -> "K(${esc(s.text)})"
            is MdSpan.Link -> "A(${spans(s.children)}|${esc(s.url)}|${esc(s.title ?: "")})"
            is MdSpan.Image -> "M(${esc(s.alt)}|${esc(s.url)}|${esc(s.title ?: "")})"
            is MdSpan.LineBreak -> "N(${s.hard})"
        }
    } + "]"

    private fun canonOld(blocks: List<app.keyport.ide.mdold.MdBlock>): String = blocks.joinToString(",") { b ->
        when (b) {
            is app.keyport.ide.mdold.MdBlock.Heading -> "H${b.level}(${spansOld(b.spans)})"
            is app.keyport.ide.mdold.MdBlock.Paragraph -> "P(${spansOld(b.spans)})"
            is app.keyport.ide.mdold.MdBlock.CodeBlock -> "C(${esc(b.language ?: "")}|${esc(b.code)}|${b.fenced})"
            is app.keyport.ide.mdold.MdBlock.BlockQuote -> "Q(${canonOld(b.blocks)})"
            is app.keyport.ide.mdold.MdBlock.ListBlock -> "L(${b.ordered},${b.start},${b.tight}," +
                b.items.joinToString(",") { "I(${it.checked},${canonOld(it.blocks)})" } + ")"
            is app.keyport.ide.mdold.MdBlock.Table -> "T(${b.header.joinToString(",") { spansOld(it) }}|" +
                b.align.joinToString(",") + "|" +
                b.rows.joinToString(",") { r -> r.joinToString(",") { spansOld(it) } } + ")"
            is app.keyport.ide.mdold.MdBlock.ThematicBreak -> "HR"
        }
    }

    private fun spansOld(l: List<app.keyport.ide.mdold.MdSpan>): String = "[" + l.joinToString(",") { s ->
        when (s) {
            is app.keyport.ide.mdold.MdSpan.Text -> "T(${esc(s.text)})"
            is app.keyport.ide.mdold.MdSpan.Bold -> "B(${spansOld(s.children)})"
            is app.keyport.ide.mdold.MdSpan.Italic -> "I(${spansOld(s.children)})"
            is app.keyport.ide.mdold.MdSpan.Strike -> "S(${spansOld(s.children)})"
            is app.keyport.ide.mdold.MdSpan.Code -> "K(${esc(s.text)})"
            is app.keyport.ide.mdold.MdSpan.Link -> "A(${spansOld(s.children)}|${esc(s.url)}|${esc(s.title ?: "")})"
            is app.keyport.ide.mdold.MdSpan.Image -> "M(${esc(s.alt)}|${esc(s.url)}|${esc(s.title ?: "")})"
            is app.keyport.ide.mdold.MdSpan.LineBreak -> "N(${s.hard})"
        }
    } + "]"

    private fun esc(s: String): String =
        s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("|", "\\p").replace(",", "\\c")

    /**
     * Trailing whitespace is the separate hard-break fix, so it is out of scope for this comparison.
     * Line endings are normalised first, exactly as the parser does, or a lone \r would hide a line
     * end from the trim and show up as a false difference.
     */
    private fun normalize(src: String): String =
        src.replace("\r\n", "\n").replace('\r', '\n').split("\n").joinToString("\n") { it.trimEnd() }

    private fun same(src: String): Boolean = canon(Markdown.parse(src)) == canonOld(app.keyport.ide.mdold.Markdown.parse(src))

    // ---------------------------------------------------------------- corpus

    private val ALPHABET = listOf("*", "_", "`", "~", "[", "]", "(", ")", "!", "<", ">", "#", "-", "+", "|", ":", "\\", "&", "1.", "2)",
        " ", "  ", "\t", "\n", "\n\n", "\r\n", "\r", "a", "bc", "x y", "http://a.b/c", "```", "~~~", "    ", "> ", "- ", "* ", "[ ] ", "[x] ",
        "\"q\"", "'q'", "&amp;", "&#65;", "$$", "[[", "]]", "**", "__", "~~", "``", "![", "](", "]:", "[a]: u", "<a@b>", "<!--", "-->")

    private val FIXED = listOf(
        "# h1\n\npara **b** *i* `c` [l](u)\n",
        "> quote\n> more\n\n- [x] done\n- [ ] todo\n\n1. one\n2. two\n",
        "| a | b |\n|:--|--:|\n| 1 | 2 |\n\n---\n\n```py\nx=1\n```\n",
        "[ref]: http://e.com \"t\"\n\nsee [ref] and [text][ref]\n",
        "***bold italic*** and ~~struck~~ and `code` and <http://x.y>\n",
        "a  \nb\n\nc\\\nd\n",
        "```\nunclosed fence\n",
        "## h ##\n\nsetext\n======\n\nsub\n---\n",
        "- a\n  - b\n    - c\n\n> - q1\n>   - q2\n",
        "line with | pipe and & amp and \\* escape\n",
        // memo-adversarial: identical strings, shared prefixes, repeated delimiter runs
        "`` ` ``\n",
        "**a** **a** **a** **a**\n",
        "[[[[[[[[[[[[[[[[a\n",
        "```````\n",
        "~~~~~~\n",
        "**" .repeat(60) + "a" + "**".repeat(60) + "\n",
        "*".repeat(200) + "a" + "*".repeat(200) + "\n",
        "`".repeat(50) + "x" + "`".repeat(50) + "\n",
        "[".repeat(40) + "a" + "]".repeat(40) + "\n",
        "[a](b) [a](b) [a](b) [a](b)\n",
    )

    private fun soup(rnd: Random): String {
        val n = 1 + rnd.nextInt(40)
        val sb = StringBuilder()
        repeat(n) { sb.append(ALPHABET[rnd.nextInt(ALPHABET.size)]) }
        return sb.toString()
    }

    private fun repeatDocs(target: Int): String {
        val sb = StringBuilder()
        var i = 0
        while (sb.length < target) {
            sb.append("## Section $i\n\nprose **b** `c` [l](u) and more words to fill the line out.\n\n- one\n- two\n\n")
            i++
        }
        return sb.toString()
    }

    /** Exposed for the shrinker used while developing this test. */
    fun canonForTest(blocks: List<MdBlock>): String = canon(blocks)
    fun canonOldForTest(blocks: List<app.keyport.ide.mdold.MdBlock>): String = canonOld(blocks)

    @JvmStatic
    /** Every case, returning the number that failed. main exits on it; the JUnit class below fails on it. */
    fun run(): Int {
        pass = 0
        fail = 0
        ran = 0
        val corpus = ArrayList<String>(FIXED.size + 3000)
        FIXED.forEach { corpus.add(normalize(it)) }

        val rnd = Random(20261205)
        repeat(3000) { corpus.add(normalize(soup(rnd))) }
        // same soup, different seeds, and long realistic documents
        val rnd2 = Random(7)
        repeat(500) { corpus.add(normalize(soup(rnd2))) }
        for (size in listOf(2_000, 12_000, 60_000, 200_000)) corpus.add(normalize(repeatDocs(size)))

        var mismatches = 0
        var firstBad: String? = null
        for (src in corpus) {
            val a = canon(Markdown.parse(src))
            val b = canonOld(app.keyport.ide.mdold.Markdown.parse(src))
            if (a != b) {
                mismatches++
                if (firstBad == null) firstBad = src
            }
        }
        check("differential: every document parses identically with and without the memo", mismatches == 0,
            { "$mismatches of ${corpus.size} differ; first: ${firstBad?.take(200)}" })
        println("  compared ${corpus.size} documents, $mismatches differences")

        // the memo must also not change a *repeated* parse of the same document (cache reuse across calls)
        val big = normalize(repeatDocs(60_000))
        val once = canon(Markdown.parse(big))
        var stable = true
        repeat(5) { if (canon(Markdown.parse(big)) != once) stable = false }
        check("differential: repeated parses of one document are stable", stable)

        // and two different documents parsed in a row must not leak into each other
        val a = "**a** `x` [l](u)\n"
        val b = "plain text with no delimiters\n"
        canon(Markdown.parse(a)); canon(Markdown.parse(b))
        check("differential: a parse does not leak into the next", canon(Markdown.parse(a)) == canon(Markdown.parse(a)))

        println("MarkdownMemoDiffTest: $pass passed, $fail failed")
        return fail
    }

    @JvmStatic
    fun main(args: Array<String>) { if (run() > 0) System.exit(1) }
}

/**
 * THE SAME CASES, UNDER THE GATE. MarkdownMemoDiffTest is an object with a main, and `gradle :app:testDebugUnitTest` runs JUnit classes
 * only, so its assertions never ran in CI while the census counted the @Test methods it can see and reported a whole
 * suite. This class is what makes them part of the build.
 */
class MarkdownMemoDiffJUnitTest {
    @Test fun everyCasePasses() {
        assertEquals("MarkdownMemoDiffTest failures", 0, MarkdownMemoDiffTest.run())
    }

    /**
     * THE OTHER HALF: the cases this file is supposed to have are the cases it ran.
     *
     * A zero from run() means nothing failed, and it is also what a file returns when its cases stop being called -
     * a deleted line, a `return` above them, a list of checks that is no longer walked. The number below is the count
     * measured on the tree this landed on, so a case that goes missing moves it.
     */
    @Test fun everyCaseIsStillCalled() {
        MarkdownMemoDiffTest.run()
        assertEquals("MarkdownMemoDiffTest ran a different number of cases", 3, MarkdownMemoDiffTest.ran)
    }
}
