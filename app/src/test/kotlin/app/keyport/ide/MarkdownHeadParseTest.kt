package app.keyport.ide

import java.util.Random

/**
 * Plain-JVM test, no junit. Run: MarkdownHeadParseTest.main
 *
 * The preview parses a head of the document, paints it, then parses the rest behind it. This
 * proves the split changes nothing: for every document, the head that parseTail re-reads plus the
 * tail must equal Markdown.parse of the whole document, block for block. Reference definitions are
 * the interesting case, because a link can point at a definition the head never saw.
 */
object MarkdownHeadParseTest {
    private var pass = 0
    private var fail = 0
    private fun check(name: String, cond: Boolean, info: () -> String = { "" }) {
        if (cond) pass++ else { fail++; println("FAIL: $name ${info()}") }
    }

    private fun canon(blocks: List<MdBlock>): String = MarkdownMemoDiffTest.canonForTest(blocks)

    /** Full parse against head+tail at every cut, which is the property the view relies on. */
    private fun agree(name: String, src: String, cuts: IntArray = intArrayOf(1, 2, 3, 7, 40, 500)) {
        val full = Markdown.parse(src)
        val fullCanon = canon(full)
        for (k in cuts) {
            val head = Markdown.parseHead(src, k)
            val tail = Markdown.parseTail(head)
            val joined = tail.headBlocks + tail.blocks
            check("$name k=$k head is within the document", head.blocks.size <= full.size) {
                "\n  head ${head.blocks.size} blocks, document ${full.size}"
            }
            check("$name k=$k head+tail equals the document", canon(joined) == fullCanon) {
                "\n  got:      ${canon(joined).take(500)}\n  expected: ${fullCanon.take(500)}"
            }
            check("$name k=$k head covers a prefix of the document",
                canon(tail.headBlocks) == canon(full.take(tail.headBlocks.size))) {
                "\n  head: ${canon(tail.headBlocks).take(300)}\n  doc:  ${canon(full.take(tail.headBlocks.size)).take(300)}"
            }
            check("$name k=$k tail is the remainder", joined.size == full.size) {
                "\n  joined ${joined.size}, document ${full.size}"
            }
            check("$name k=$k stops at a block boundary", head.blocks.isNotEmpty() || full.isEmpty()) {
                "\n  head produced no blocks"
            }
        }
        val big = Markdown.parseHead(src, 1 shl 20)
        val bigTail = Markdown.parseTail(big)
        check("$name whole document leaves no tail", bigTail.blocks.isEmpty())
        check("$name whole document settles on the same blocks", canon(bigTail.headBlocks) == fullCanon)
        check("$name whole document reports done", big.done)
    }

    private val FIXED = listOf(
        "forward reference" to "See [a][x] and [b][y] here.\n\n[x]: https://example.com/x\n[y]: /y \"Y\"\n",
        "backward reference" to "[x]: /x\n\nSee [a][x] here.\n",
        "reference used twice" to "[a][x] then [b][x]\n\n[x]: /x\n",
        "undefined reference" to "See [a][nope] here.\n",
        "definition inside a fence" to "```\n[x]: /not-a-def\n```\n\nSee [a][x].\n",
        "definition mid paragraph" to "para line\n[x]: /x\n\nSee [a][x].\n",
        "definition inside a list" to "- item\n  [x]: /x\n\nSee [a][x].\n",
        "shortcut reference" to "[x]\n\n[x]: /x\n",
        "collapsed reference" to "[x][]\n\n[x]: /x\n",
        "crlf" to "See [a][x].\r\n\r\n[x]: /x\r\n",
        "empty" to "",
        "blank only" to "\n\n\n",
        "single line" to "just text",
        "heading and list" to "# H\n\n- a\n- b\n\n> q\n\n| a | b |\n|---|---|\n| 1 | 2 |\n"
    )

    private val TOKENS = listOf(
        "text ", "more ", "\n", "\n\n", "[a]", "[a][x]", "[b][y]", "[x]: /x\n", "[y]: /y \"t\"\n",
        "*", "**", "`", "```\n", "> ", "- ", "1. ", "| a | b |\n", "|---|---|\n", "#", "\\", "&amp;",
        "<https://e.com>", "![i](/i.png)", "\r\n", "    ", "\t"
    )

    private fun soup(rnd: Random): String {
        val n = 1 + rnd.nextInt(60)
        val sb = StringBuilder()
        repeat(n) { sb.append(TOKENS[rnd.nextInt(TOKENS.size)]) }
        return sb.toString()
    }

    /** A document big enough that the head is a small part of it, with references at the bottom. */
    private fun longDoc(blocks: Int): String {
        val sb = StringBuilder()
        repeat(blocks) { i ->
            sb.append("## Section $i\n\nProse with **bold**, `code` and a [link][r$i] in it.\n\n")
            if (i % 3 == 0) sb.append("- one\n- two\n\n")
            if (i % 5 == 0) sb.append("```kotlin\nval x = $i\n```\n\n")
        }
        repeat(blocks) { i -> sb.append("[r$i]: https://example.com/$i\n") }
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        for ((name, src) in FIXED) agree(name, src)

        val rnd = Random(20261206L)
        var n = 0
        repeat(2000) {
            val src = soup(rnd)
            agree("soup #$n", src, intArrayOf(1, 2, 5))
            n++
        }

        agree("long document, references at the bottom", longDoc(60), intArrayOf(1, 5, 40, 200))
        // every section links to a definition below it: the head cannot know those until the tail
        val forced = longDoc(60)
        val head = Markdown.parseHead(forced, 4)
        val tail = Markdown.parseTail(head)
        check("forward references are corrected in the head", canon(tail.headBlocks) != canon(head.blocks))
        check("forward references still match the document", canon(tail.headBlocks + tail.blocks) == canon(Markdown.parse(forced)))

        println("MarkdownHeadParseTest: $pass passed, $fail failed")
        if (fail > 0) throw AssertionError("$fail failed")
    }
}
