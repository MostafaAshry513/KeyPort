package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Ruby's block walk, walked over the shapes that make it harder than Lua's.
 *
 * THE DEFECT THIS HOLDS SHUT. Ruby had no scope rule, so a .rb file offered the whole buffer: measured on a two-method
 * class, the local of `def one` was offered inside `def two`, which is the defect the scoped word list exists to remove.
 *
 * WHY THE SHAPES AND NOT ONE TYPED CASE. `if`, `unless`, `while` and `until` are modifiers as well as openers; `do`
 * after a loop head belongs to the loop; `rescue`, `ensure`, `elsif`, `when` and `then` continue a block; `{ }` nests
 * with `end`. A walk that gets any of them wrong either offers another method's locals - noise - or closes the caret's
 * own method early and drops its locals, which is the direction that matters.
 *
 * THE WALK FOUND ITS OWN BUG TWICE BEFORE THIS FILE EXISTED: a tokenizer that emitted whitespace as a token made every
 * line's first token a space, so an `if` never opened and sample 2 below lost the caret's own local - and then the fix
 * for that merged words across spaces. Both were caught by these samples and not by reading the code.
 */
class RubyBlocksTest {

    private data class Case(val name: String, val text: String, val mustHave: List<String>, val mustNot: List<String>)

    private fun offered(text: String): List<String> {
        val i = text.indexOf("<C>")
        val t = text.removeRange(i, i + 3)
        val before = t.substring(0, i)
        val line = before.count { it == '\n' }
        return ScopedWords.inScope(t, line, 0, "source.ruby")
    }

    private val cases = listOf(
        Case("two methods in a class", "class A\n  def one\n    alpha = 1\n  end\n  def two\n    beta = 2\n<C>\n  end\nend\n", listOf("beta"), listOf("alpha")),
        Case("a nested if inside the method", "def m\n  mine = 1\n  if mine > 0\n    inner = 2\n  end\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("a modifier if", "def m\n  x = 1 if ready\n  mine = 2\n<C>\nend\n", listOf("x", "mine"), emptyList()),
        Case("a while ... do ... end", "def m\n  mine = 1\n  while mine < 3 do\n    inner = 2\n  end\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("a one-line def", "def short; end\ndef m\n  mine = 1\n<C>\nend\n", listOf("mine"), listOf("short")),
        Case("a brace block over lines", "def m\n  mine = 1\n  list.map { |x|\n    inner = x\n  }\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("begin rescue ensure", "def m\n  mine = 1\n  begin\n    risky\n  rescue\n    inner = 2\n  ensure\n    last = 3\n  end\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("a class constant beside a method", "class A\n  LIMIT = 10\n  def m\n    mine = 1\n<C>\n  end\nend\n", listOf("mine", "LIMIT"), emptyList()),
        Case("case and when", "def m\n  mine = 1\n  case mine\n  when 1\n    one = 1\n  end\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("a modifier unless and while", "def m\n  a = 1 unless done\n  b = 2 while busy\n  mine = 3\n<C>\nend\n", listOf("a", "b", "mine"), emptyList()),
        Case("the caret inside a nested block", "def m\n  mine = 1\n  if mine > 0\n    inner = 2\n<C>\n  end\nend\n", listOf("mine", "inner"), emptyList()),
        Case("a heredoc with an end in it", "def m\n  text = <<~EOS\n    end\n  EOS\n  mine = 1\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("an endless def", "def answer = 42\ndef m\n  mine = 1\n<C>\nend\n", listOf("mine"), listOf("answer")),
        Case("class << self", "class A\n  class << self\n    def make\n      mine = 1\n<C>\n    end\n  end\nend\n", listOf("mine"), emptyList()),
        Case("loop do at the start of a line", "def m\n  loop do\n    inner = 1\n    break\n  end\n  mine = 2\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("a ternary and a safe navigation", "def m\n  x = a ? b : c\n  mine = 1\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("a string with a brace and an interpolation", "def m\n  s = \"#{x} { end\"\n  mine = 1\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("an unless block", "def m\n  unless ready\n    inner = 1\n  end\n  mine = 2\n<C>\nend\n", listOf("mine"), emptyList()),
        // HEREDOCS: the body is not code, and an `end` inside one used to close the method it sat in. Measured before
        // the fix: a heredoc in an earlier method leaked that method's local into the next, and a heredoc in the caret's
        // own method cut it short so a local declared above the heredoc was dropped - the dangerous direction.
        Case("a heredoc in an earlier method", "class A\n  def one\n    text = <<~EOS\n      end\n    EOS\n    alpha = 1\n  end\n  def two\n    beta = 2\n<C>\n  end\nend\n", listOf("beta"), listOf("alpha")),
        Case("a heredoc in the caret's own method", "def m\n  text = <<~EOS\n    end\n  EOS\n  mine = 1\n<C>\nend\n", listOf("text", "mine"), emptyList()),
        Case("a heredoc body that looks like a block opener", "def m\n  sql = <<~SQL\n    if x\n    select end from t\n  SQL\n  mine = 1\n<C>\nend\n", listOf("mine"), emptyList()),
        Case("two heredocs in one method", "def m\n  a = <<~A\n    end\n  A\n  b = <<~B\n    end\n  B\n  mine = 1\n<C>\nend\n", listOf("a", "b", "mine"), emptyList()),
        Case("a left shift is not a heredoc", "def m\n  bits = flags << 2\n  mine = 1\n<C>\nend\n", listOf("bits", "mine"), emptyList()),
        // LITERALS AND LINE-BREAK SHAPES, each measured before it was fixed. `%w[end foo]` closed the method it was
        // written in, so the method's own header and everything above the literal stopped being offered; `%Q{#{x}}`
        // lost everything from the `#` on because the comment was stripped before the literal was blanked; `while` with
        // its `do` on the next line opened the loop twice and its single `end` left the method open for ever. Each case
        // asserts the method's own name, so a walk that fails to find the method fails here.
        Case("a %w literal holding end", "def m\n  words = %w[end foo]\n  mine = 1\n<C>\nend\n", listOf("m", "mine", "words"), emptyList()),
        Case("a %q literal holding a brace", "def m\n  s = %q{ end }\n  mine = 1\n<C>\nend\n", listOf("m", "mine", "s"), emptyList()),
        Case("a %Q literal with an interpolation", "def m\n  s = %Q{#{x} }\n  mine = 1\n<C>\nend\n", listOf("m", "mine", "s"), emptyList()),
        Case("a while whose do is on the next line", "def m\n  mine = 1\n  while mine < 3\n  do\n    inner = 2\n  end\n<C>\nend\n", listOf("m", "mine"), emptyList()),
        Case("a character literal", "def m\n  ch = ?e\n  mine = 1\n<C>\nend\n", listOf("m", "mine", "ch"), emptyList()),
        Case("a regexp with a quantifier brace", "def m\n  re = /{2}/\n  mine = 1\n<C>\nend\n", listOf("m", "mine", "re"), emptyList()),
        Case("two classes", "class A\n  def one\n    alpha = 1\n  end\nend\nclass B\n  def two\n    beta = 2\n<C>\n  end\nend\n", listOf("beta"), listOf("alpha")),
    )

    @Test fun everyShapeOffersWhatIsInScopeAndNothingFromAnotherMethod() {
        for (c in cases) {
            val words = offered(c.text)
            for (w in c.mustHave) assertTrue("${c.name}: $w is in scope and must be offered", w in words)
            for (w in c.mustNot) assertFalse("${c.name}: $w belongs to another method", w in words)
        }
    }

    @Test fun rubyHasAScopeRuleAndItOnlyRemovesWords() {
        assertTrue("ruby has a scope rule", ScopedWords.handles("source.ruby"))
        val text = "class A\n  def m\n    mine = 1\n    mine\n  end\nend\n"
        val scoped = ScopedWords.inScope(text, 2, 4, "source.ruby")
        assertTrue("the scope can only remove words", (scoped.toSet() - ScopedWords.words(text).toSet()).isEmpty())
        assertTrue("the method's own local survives", "mine" in scoped)
    }

    @Test fun theWalkNamesItsBlocksAndTheirLines() {
        val text = "class A\n  def m\n    if x\n      y\n    end\n  end\nend\n"
        val blocks = RubyBlocks.blocks(text)
        assertEquals("class, def and if, in that order", listOf("class", "def", "if"), blocks.map { it.kind })
        assertEquals("the if closes before the def", listOf(6, 5, 4), blocks.map { it.close })
    }
}
