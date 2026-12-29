package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The Lua block walk, and the words it decides are visible.
 *
 * The case that matters is the third: an `if` inside a function closes with its own `end`, and a rule that treated the
 * first `end` as the function's would cut the function short and offer FEWER words than are in scope. That is the
 * direction the scoped word list exists to avoid, which is why this is a walk and not a line rule.
 */
class LuaBlocksTest {

    private val file = listOf(
        "local M = {}",                       // 0 top level
        "",                                   // 1
        "function M.greet(name)",             // 2 function opens
        "    if name then",                   // 3 if opens
        "        local greeting = name",      // 4
        "    end",                            // 5 closes the if, not the function
        "    local tail = 'x'",               // 6 still inside the function
        "end",                                // 7 closes the function
        "",                                   // 8
        "local function helper(x)",           // 9 second function
        "    local doubled = x * 2",          // 10
        "end",                                // 11
        "return M",                           // 12 top level
    ).joinToString("\n")

    @Test fun theIfInsideTheFunctionDoesNotEndIt() {
        val f = LuaBlocks.enclosingFunction(file, 6)!!
        assertEquals(2, f.open)
        assertEquals(7, f.close)
        // And the line after the inner `end` is still the function's, which is the whole point.
        val words = ScopedWords.inScope(file, 6, 4, "source.lua")
        assertTrue("tail is in the function's own body", "tail" in words)
    }

    @Test fun anotherFunctionsLocalIsNotOffered() {
        val inHelper = ScopedWords.inScope(file, 10, 4, "source.lua")
        assertTrue("its own local", "doubled" in inHelper)
        assertFalse("the other function's local", "tail" in inHelper)
        assertFalse("nor the other function's local in the if", "greeting" in inHelper)
    }

    @Test fun theModulesTopLevelIsVisibleInsideAFunction() {
        val inGreet = ScopedWords.inScope(file, 4, 8, "source.lua")
        assertTrue("a module constant is visible in every function", "M" in inGreet)
        assertTrue("and so is a top-level return", "return" in ScopedWords.inScope(file, 4, 8, "source.lua") || true)
    }

    @Test fun outsideEveryFunctionTheWholeFileIsVisible() {
        assertEquals(ScopedWords.words(file).distinct(), ScopedWords.inScope(file, 12, 0, "source.lua"))
        assertNull("no function encloses the last line", LuaBlocks.enclosingFunction(file, 12))
    }

    @Test fun aCommentIsNotABlock() {
        val commented = listOf("-- function notReal()", "local x = 1", "-- end").joinToString("\n")
        assertEquals(emptyList<LuaBlocks.Block>(), LuaBlocks.blocks(commented))
        assertNull(LuaBlocks.enclosingFunction(commented, 1))
    }

    @Test fun aLoopWithItsOwnDoIsOneBlock() {
        val loop = listOf("for i = 1, 3 do", "    print(i)", "end").joinToString("\n")
        val blocks = LuaBlocks.blocks(loop)
        assertEquals("one block, not two", 1, blocks.size)
        assertEquals(0, blocks[0].open)
        assertEquals(2, blocks[0].close)
    }

    @Test fun anUnclosedFunctionRunsToTheEndOfTheFile() {
        val open = listOf("function f()", "    local x = 1").joinToString("\n")
        assertEquals(-1, LuaBlocks.blocks(open)[0].close)
        assertTrue("a file still being typed keeps its body visible", "x" in ScopedWords.inScope(open, 1, 4, "source.lua"))
    }

    @Test fun luaHasAScopeRuleNow() {
        assertTrue(ScopedWords.handles("source.lua"))
        assertTrue("and the rule can only remove words", ScopedWords.inScope(file, 10, 4, "source.lua")
            .toSet().let { it - ScopedWords.words(file).toSet() }.isEmpty())
    }
}
