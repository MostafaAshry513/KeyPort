package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * A .rb file had no outline at all: languageFor answered nothing for "rb", so Alt+O and the breadcrumb were empty while
 * the same tree coloured the file, named it Ruby in the status line and answered Ctrl+/ with "# ". The language had
 * become real in three tables and not in this one.
 *
 * The cases that matter are the ones a line-prefix rule gets wrong in Ruby: `def self.build` is a method called build,
 * `empty?` and `save!` carry their punctuation in the name, a commented-out definition is not a symbol, and `=begin`
 * ... `=end` hides a whole block of them.
 */
class SymbolOutlineRubyTest {
    private fun outline(text: String) = SymbolOutline.extract(text.trimIndent(), "app.rb")

    @Test fun rubyIsALanguageTheOutlineKnows() {
        assertEquals("ruby", SymbolOutline.languageFor("app.rb"))
        assertEquals("ruby", SymbolOutline.languageFor("lib/shop/cart.rb"))
        // THE RUBY-NOSCRIPT FILES ARE RUBY BY NAME, and the name rule answers a scope the outline's own switch does not
        // list: without a case for source.ruby there, a Gemfile was coloured and its breadcrumb was empty.
        assertEquals("ruby", SymbolOutline.languageFor("Gemfile"))
        assertEquals("ruby", SymbolOutline.languageFor("Rakefile"))
    }

    @Test fun classesModulesAndMethodsAreFoundWithTheirNesting() {
        val syms = outline(
            """
            module Shop
              class Cart
                def total
                end
                def self.build(items)
                end
                def empty?
                end
                def save!
                end
              end
            end
            """
        )
        assertEquals(
            listOf(
                Triple("Shop", "module", 0),
                Triple("Cart", "class", 1),
                Triple("total", "def", 2),
                Triple("build", "def", 2),
                Triple("empty?", "def", 2),
                Triple("save!", "def", 2),
            ),
            syms.map { Triple(it.name, it.kind, it.level) },
        )
    }

    @Test fun aCommentedOutDefinitionIsNotASymbol() {
        val syms = outline(
            """
            # def old_helper
            =begin
            def nope
            =end
            def real
            end
            """
        )
        assertEquals(listOf("real"), syms.map { it.name })
    }
}
