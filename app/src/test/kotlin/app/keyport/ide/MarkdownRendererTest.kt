package app.keyport.ide

/** Plain-JVM tests, no junit. Run: MarkdownRendererTest.main */
object MarkdownRendererTest {
    private var pass = 0
    private var fail = 0
    private fun check(name: String, cond: Boolean, info: () -> String = { "" }) {
        if (cond) pass++ else { fail++; println("FAIL: $name ${info()}") }
    }
    private fun eq(name: String, a: Any?, b: Any?) = check(name, a == b) { "\n  got:      $a\n  expected: $b" }
    private fun t(s: String) = MdSpan.Text(s)

    @JvmStatic
    fun main(args: Array<String>) {
        if (run() > 0) System.exit(1)
    }

    /**
     * Runs every check and returns how many failed. [main] turns that into an exit code, and the junit wrapper
     * calls this directly so the build runs these checks without a process exit taking the test worker down.
     */
    fun run(): Int {
        pass = 0; fail = 0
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
            listOf(MdBlock.Paragraph(listOf(t("a"))), MdBlock.ThematicBreak, MdBlock.ThematicBreak, MdBlock.ThematicBreak))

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
        eq("hr not list", Markdown.parse("- - -"), listOf(MdBlock.ThematicBreak))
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
        eq("hard break in a list item", Markdown.parse("- a  \n  b"),
            listOf(MdBlock.ListBlock(false, 1, true, listOf(MdListItem(listOf(
                MdBlock.Paragraph(listOf(t("a"), MdSpan.LineBreak(true), t("b")))))))))
        eq("reference definition with trailing spaces", Markdown.parse("[x]: http://e.com  \n\n[x]"),
            listOf(MdBlock.Paragraph(listOf(MdSpan.Link(listOf(t("x")), "http://e.com", null)))))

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
}
