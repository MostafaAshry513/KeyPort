package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** Plain-JVM tests, no junit. Run: MarkdownRendererTest.main */
object MarkdownRendererTest {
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
    private fun eq(name: String, a: Any?, b: Any?) = check(name, noLines(a) == noLines(b)) { "\n  got:      $a\n  expected: $b" }

    /**
     * THE STRUCTURE A CASE IS ABOUT, WITH THE SOURCE LINES TAKEN OUT.
     *
     * Every block now carries the document line it came from, so a case written before that field existed would compare
     * a line against -1 and red on a value it was never about. The line has its own cases in MdSourceLinesTest; these
     * compare shape.
     */
    private fun noLines(v: Any?): Any? = when (v) {
        is List<*> -> v.map { noLines(it) }
        is MdBlock.Heading -> v.copy(line = -1)
        is MdBlock.Paragraph -> v.copy(line = -1)
        is MdBlock.CodeBlock -> v.copy(line = -1)
        is MdBlock.BlockQuote -> v.copy(blocks = noLines(v.blocks) as List<MdBlock>, line = -1)
        is MdBlock.ListBlock -> v.copy(items = noLines(v.items) as List<MdListItem>, line = -1, footnotes = false)
        is MdBlock.Table -> v.copy(line = -1, rowLines = emptyList())
        is MdBlock.ThematicBreak -> v.copy(line = -1)
        is MdListItem -> v.copy(blocks = noLines(v.blocks) as List<MdBlock>)
        else -> v
    }
    private fun t(s: String) = MdSpan.Text(s)

    /** Every case, returning the number that failed. main exits on it; the JUnit class below fails on it. */
    fun run(): Int {
        pass = 0
        fail = 0
        ran = 0
        // headings
        eq("atx", Markdown.parse("# Hi\n## Two ##\n###### Six"),
            listOf(MdBlock.Heading(1, listOf(t("Hi"))), MdBlock.Heading(2, listOf(t("Two"))), MdBlock.Heading(6, listOf(t("Six")))))
        eq("not heading", Markdown.parse("#nope"), listOf(MdBlock.Paragraph(listOf(t("#nope")))))
        eq("setext", Markdown.parse("Title\n=====\nSub\n---"),
            listOf(MdBlock.Heading(1, listOf(t("Title"))), MdBlock.Heading(2, listOf(t("Sub")))))

        // emphasis
        eq("bold italic", Markdown.parseInline("a **b** *c* _d_ __e__"),
            listOf(t("a "), MdSpan.Bold(listOf(t("b"))), t(" "), MdSpan.Italic(listOf(t("c"))), t(" "),
                MdSpan.Italic(listOf(t("d"))), t(" "), MdSpan.Bold(listOf(t("e")))))
        eq("triple", Markdown.parseInline("***x***"), listOf(MdSpan.Bold(listOf(MdSpan.Italic(listOf(t("x")))))))
        eq("nested", Markdown.parseInline("**a *b* c**"),
            listOf(MdSpan.Bold(listOf(t("a "), MdSpan.Italic(listOf(t("b"))), t(" c")))))
        eq("snake_case untouched", Markdown.parseInline("snake_case_name"), listOf(t("snake_case_name")))
        eq("2 * 3 * 4", Markdown.parseInline("2 * 3 * 4"), listOf(t("2 * 3 * 4")))
        eq("strike", Markdown.parseInline("~~x~~"), listOf(MdSpan.Strike(listOf(t("x")))))
        eq("escape", Markdown.parseInline("\\*lit\\*"), listOf(t("*lit*")))
        eq("unclosed", Markdown.parseInline("**oops"), listOf(t("**oops")))

        // code
        eq("inline code", Markdown.parseInline("use `a*b` now"), listOf(t("use "), MdSpan.Code("a*b"), t(" now")))
        eq("double tick", Markdown.parseInline("``a`b``"), listOf(MdSpan.Code("a`b")))
        eq("fence", Markdown.parse("```python\nx = 1\n\nprint(x)\n```\nafter"),
            listOf(MdBlock.CodeBlock("python", "x = 1\n\nprint(x)", true), MdBlock.Paragraph(listOf(t("after")))))
        eq("tilde fence no lang", Markdown.parse("~~~\n# not heading\n~~~"),
            listOf(MdBlock.CodeBlock(null, "# not heading", true)))
        eq("unclosed fence", Markdown.parse("```\nabc"), listOf(MdBlock.CodeBlock(null, "abc", true)))
        eq("indented code", Markdown.parse("para\n\n    code1\n    code2"),
            listOf(MdBlock.Paragraph(listOf(t("para"))), MdBlock.CodeBlock(null, "code1\ncode2", false)))

        // links
        eq("link", Markdown.parseInline("[go](http://x.io \"T\")"),
            listOf(MdSpan.Link(listOf(t("go")), "http://x.io", "T")))
        eq("link emph text", Markdown.parseInline("[**b**](u)"), listOf(MdSpan.Link(listOf(MdSpan.Bold(listOf(t("b")))), "u")))
        eq("link parens", Markdown.parseInline("[a](http://x/(y))"), listOf(MdSpan.Link(listOf(t("a")), "http://x/(y)")))
        eq("image", Markdown.parseInline("![alt](p.png)"), listOf(MdSpan.Image("alt", "p.png")))
        eq("autolink", Markdown.parseInline("<https://a.b/c>"), listOf(MdSpan.Link(listOf(t("https://a.b/c")), "https://a.b/c")))
        eq("bare url", Markdown.parseInline("see https://a.b/c. ok"),
            listOf(t("see "), MdSpan.Link(listOf(t("https://a.b/c")), "https://a.b/c"), t(". ok")))
        eq("brackets no link", Markdown.parseInline("a [b] c"), listOf(t("a [b] c")))
        eq("ref link", Markdown.parse("[x][r]\n\n[r]: http://r.io \"Ti\""),
            listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("x")), "http://r.io", "Ti")))))
        eq("shortcut ref", Markdown.parse("[r]\n\n[r]: http://r.io"),
            listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("r")), "http://r.io")))))

        // breaks / entities
        eq("hard break", Markdown.parseInline("a  \nb"), listOf(t("a"), MdSpan.LineBreak(true), t("b")))
        eq("soft break", Markdown.parseInline("a\nb"), listOf(t("a"), MdSpan.LineBreak(false), t("b")))
        eq("backslash break", Markdown.parseInline("a\\\nb"), listOf(t("a"), MdSpan.LineBreak(true), t("b")))
        eq("entities", Markdown.parseInline("a &amp; b &lt;"), listOf(t("a & b <")))
        eq("plain text", Markdown.plainText(Markdown.parseInline("**a** `b` [c](d)")), "a b c")

        // paragraphs
        val ps = Markdown.parse("one\ntwo\n\nthree")
        eq("2 paragraphs", ps.size, 2)
        eq("hr", Markdown.parse("a\n\n***\n\n---\n\n___"),
            listOf(MdBlock.Paragraph(listOf(t("a"))), MdBlock.ThematicBreak(), MdBlock.ThematicBreak(), MdBlock.ThematicBreak()))

        // quotes
        eq("quote", Markdown.parse("> a\n> b\n>\n> # H"),
            listOf(MdBlock.BlockQuote(listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(false), t("b"))),
                MdBlock.Heading(1, listOf(t("H")))))))
        eq("lazy quote", Markdown.parse("> a\nb"),
            listOf(MdBlock.BlockQuote(listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(false), t("b")))))))
        val nq = Markdown.parse("> a\n> > b")[0] as MdBlock.BlockQuote
        check("nested quote", nq.blocks.size == 2 && nq.blocks[1] is MdBlock.BlockQuote)

        // lists
        val l1 = Markdown.parse("- a\n- b\n- c")[0] as MdBlock.ListBlock
        check("bullets", !l1.ordered && l1.items.size == 3 && l1.tight)
        val l2 = Markdown.parse("3. a\n4. b")[0] as MdBlock.ListBlock
        check("ordered start", l2.ordered && l2.start == 3 && l2.items.size == 2)
        val l3 = Markdown.parse("- a\n  - b\n  - c\n- d")[0] as MdBlock.ListBlock
        check("nested list", l3.items.size == 2 && l3.items[0].blocks.size == 2 && l3.items[0].blocks[1] is MdBlock.ListBlock)
        eq("nested size", (l3.items[0].blocks[1] as MdBlock.ListBlock).items.size, 2)
        val l4 = Markdown.parse("- a\n\n- b")[0] as MdBlock.ListBlock
        check("loose", !l4.tight && l4.items.size == 2)
        val l5 = Markdown.parse("- [ ] todo\n- [x] done")[0] as MdBlock.ListBlock
        eq("task", l5.items.map { it.checked }, listOf(false, true))
        val l6 = Markdown.parse("- a\n* b")
        eq("marker change = 2 lists", l6.size, 2)
        val l7 = Markdown.parse("- a\n\n  ```\n  code\n  ```\n- b")[0] as MdBlock.ListBlock
        check("code in item", l7.items[0].blocks.any { it is MdBlock.CodeBlock })
        val l8 = Markdown.parse("1. a\n   lazy\n2. b")[0] as MdBlock.ListBlock
        eq("lazy item", l8.items[0].blocks, listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(false), t("lazy")))))
        eq("para then list", Markdown.parse("text\n- a").size, 2)
        eq("hr not list", Markdown.parse("- - -"), listOf(MdBlock.ThematicBreak()))
        eq("number text not list", Markdown.parse("text\n2. x").size, 1)

        // tables
        val tb = Markdown.parse("| A | B |\n|:--|--:|\n| 1 | **2** |\n| x |")[0] as MdBlock.Table
        eq("table align", tb.align, listOf(MdAlign.LEFT, MdAlign.RIGHT))
        eq("table header", tb.header, listOf(listOf(t("A")), listOf(t("B"))))
        eq("table rows", tb.rows.size, 2)
        eq("table bold", tb.rows[0][1], listOf(MdSpan.Bold(listOf(t("2")))))
        eq("table pad", tb.rows[1], listOf(listOf(t("x")), emptyList()))
        val tb2 = Markdown.parse("a | b\n--- | ---\n1 | 2")[0]
        check("table no pipes", tb2 is MdBlock.Table)
        eq("pipe escaped", ((Markdown.parse("|a|b|\n|-|-|\n|x\\|y|z|")[0]) as MdBlock.Table).rows[0][0], listOf(t("x|y")))
        check("not a table", Markdown.parse("a | b\nplain")[0] is MdBlock.Paragraph)

        // hard and soft line breaks, through the block parser (the path the preview uses)
        eq("hard break two spaces", Markdown.parse("a  \nb"),
            listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(true), t("b")))))
        eq("hard break backslash", Markdown.parse("a\\\nb"),
            listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(true), t("b")))))
        eq("soft break", Markdown.parse("a\nb"),
            listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(false), t("b")))))
        eq("one trailing space is not a break", Markdown.parse("a \nb"),
            listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(false), t("b")))))
        eq("break spaces do not leak into the text", Markdown.parse("a   \nb"),
            listOf(MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(true), t("b")))))
        eq("trailing spaces at paragraph end are dropped", Markdown.parse("a  \n\nb  \n"),
            listOf(MdBlock.Paragraph(listOf(t("a"))), MdBlock.Paragraph(listOf(t("b")))))
        // THE ITEM CARRIES ITS OWN DOCUMENT LINE, and this case predated that: -1 is the default for "the parser could
        // not place it", and a real item on the first line of the document is line 0. MdTaskToggle.toggle() reads that
        // number as a 0-based line index, so a -1 here would have asserted that a task box cannot be ticked at all.
        eq("hard break in a list item", Markdown.parse("- a  \n  b"),
            listOf(MdBlock.ListBlock(false, 1, true, listOf(MdListItem(listOf(
                MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(true), t("b")))), line = 0)))))
        eq("reference definition with trailing spaces", Markdown.parse("[x]: http://e.com  \n\n[x]"),
            listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("x")), "http://e.com", null)))))

        // footnotes: a reference is its number, the notes print at the end in citation order, and a reference with no
        // definition is left as the author wrote it rather than becoming a link to nowhere
        eq("footnote ref and note", Markdown.parse("See[^1].\n\n[^1]: the note"),
            listOf(MdBlock.Paragraph(listOf(t("See"), MdSpan.Link(listOf(t("1")), "#fn-1"), t("."))),
                MdBlock.ListBlock(true, 1, true, listOf(MdListItem(listOf(MdBlock.Paragraph(listOf(t("the note")))))))))
        eq("a footnote definition is not a link definition", Markdown.parse("[^1]: not a url\n\n[^1]"),
            listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("1")), "#fn-1"))),
                MdBlock.ListBlock(true, 1, true, listOf(MdListItem(listOf(MdBlock.Paragraph(listOf(t("not a url")))))))))
        eq("notes print in citation order, not definition order",
            Markdown.parse("b[^b] then a[^a]\n\n[^a]: first written\n[^b]: second written"),
            listOf(MdBlock.Paragraph(listOf(t("b"), MdSpan.Link(listOf(t("1")), "#fn-1"), t(" then a"),
                MdSpan.Link(listOf(t("2")), "#fn-2"))),
                MdBlock.ListBlock(true, 1, true, listOf(
                    MdListItem(listOf(MdBlock.Paragraph(listOf(t("second written"))))),
                    MdListItem(listOf(MdBlock.Paragraph(listOf(t("first written")))))))))
        eq("a reference with no definition is left as written", Markdown.parse("See[^nope]."),
            listOf(MdBlock.Paragraph(listOf(t("See[^nope].")))))
        eq("a link definition still works beside a footnote", Markdown.parse("[x]: http://e.com\n\n[x] and [^1]\n\n[^1]: n"),
            listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("x")), "http://e.com", null), t(" and "),
                MdSpan.Link(listOf(t("1")), "#fn-1"))),
                MdBlock.ListBlock(true, 1, true, listOf(MdListItem(listOf(MdBlock.Paragraph(listOf(t("n")))))))))
        // SABOTAGE=1 ASSERTS THE PRE-FIX RENDERING, and must fail. Before this change `[^1]: the note` was a link
        // DEFINITION whose URL was the note's own words, and the reference printed as a link labelled `^1` pointing at
        // them. Asserting that here is what proves the assertions above are coupled to the behaviour rather than to a
        // shape that would hold either way.
        if (System.getenv("SABOTAGE") == "1") {
            eq("SABOTAGE: the pre-fix misparse",
                Markdown.parse("[^1]: the note\n\n[^1]"),
                listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("^1")), "the note", null)))))
        }

        // robustness
        check("empty", Markdown.parse("").isEmpty())
        check("crlf", Markdown.parse("# a\r\n\r\nb").size == 2)
        val big = StringBuilder()
        repeat(2000) { big.append("# H$it\n\n**b** `c` [l](u)\n\n- a\n- b\n\n") }
        val t0 = System.nanoTime()
        eq("big", Markdown.parse(big.toString()).size, 6000)
        check("fast", (System.nanoTime() - t0) / 1_000_000 < 3000)
        check("deep emph no crash", Markdown.parseInline("*".repeat(500) + "a" + "*".repeat(500)).isNotEmpty())
        check("weird brackets", Markdown.parseInline("[[[[[[a](b)").isNotEmpty())

        println("MarkdownRendererTest: $pass passed, $fail failed")
        return fail
    }

    @JvmStatic
    fun main(args: Array<String>) { if (run() > 0) System.exit(1) }
}

/**
 * THE SAME CASES, UNDER THE GATE. MarkdownRendererTest is an object with a main, and `gradle :app:testDebugUnitTest` runs
 * JUnit classes only - so its assertions ran on a developer's machine and never in CI, while the census counted the
 * @Test methods it can see and reported a whole suite. This class is what makes those assertions part of the build.
 */
class MarkdownRendererJUnitTest {
    @Test fun everyRendererCasePasses() {
        assertEquals("MarkdownRendererTest failures", 0, MarkdownRendererTest.run())
    }

    /**
     * THE OTHER HALF: the cases this file is supposed to have are the cases it ran.
     *
     * A zero from run() means nothing failed, and it is also what a file returns when its cases stop being called -
     * a deleted line, a `return` above them, a list of checks that is no longer walked. The number below is the count
     * measured on the tree this landed on, so a case that goes missing moves it.
     */
    @Test fun everyCaseIsStillCalled() {
        MarkdownRendererTest.run()
        assertEquals("MarkdownRendererTest ran a different number of cases", 75, MarkdownRendererTest.ran)
    }
}
