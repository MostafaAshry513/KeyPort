package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The Lua outline, in the same change as the grammar.
 *
 * Ruby and Groovy each became real in the extension table, the grammar index and the comment table first, and the
 * outline learned them afterwards - so a .rb or .gradle file was coloured, named in the status line, commentable with
 * Ctrl+/, and had an empty breadcrumb. The point of this file is that Lua does not repeat that: the grammar lands with
 * an outline and with the assertions that say what it lists.
 */
class SymbolOutlineLuaTest {

    private val lua = listOf(
        "local M = {}",
        "",
        "function M.greet(name)",
        "    print(name)",
        "end",
        "",
        "local function helper(x)",
        "    return x",
        "end",
        "",
        "M.run = function()",
        "    helper(1)",
        "end",
        "",
        "-- function commented_out()",
        "return M",
    ).joinToString("\n")

    @Test fun aLuaFileOutlinesItsFunctions() {
        val names = SymbolOutline.extract(lua, "probe.lua").map { it.name }
        assertEquals(listOf("M.greet", "helper", "M.run"), names)
    }

    @Test fun aCommentedOutFunctionIsNotASymbol() {
        assertEquals(false, SymbolOutline.extract(lua, "probe.lua").any { it.name.contains("commented_out") })
    }

    @Test fun aLuaFunctionIsKindFunction() {
        assertEquals(setOf("function"), SymbolOutline.extract(lua, "probe.lua").map { it.kind }.toSet())
    }

    @Test fun theExtensionIsWhatAsksForIt() {
        assertEquals("lua", SymbolOutline.languageFor("probe.lua"))
        assertEquals("lua", SymbolOutline.languageFor("init.lua"))
        assertNull("a file with no Lua extension is not a Lua file", SymbolOutline.languageFor("probe.txt"))
    }

    /** The block comment arrived with the grammar: `--[[ ]]` is Lua's, and the chord did nothing before. */
    @Test fun luaHasItsBlockComment() {
        assertEquals("--[[", CommentSyntax.block("source.lua")?.first)
        assertEquals("]]", CommentSyntax.block("source.lua")?.second)
        assertTrue("and its line comment", CommentSyntax.linePrefix("source.lua") == "-- ")
    }
}
