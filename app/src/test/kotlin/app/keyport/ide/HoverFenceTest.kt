package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class HoverFenceTest {
    @Test fun fencesAreDroppedAndCodeKept() {
        val h = LspClient.parseHover(mapOf("contents" to mapOf("kind" to "markdown", "value" to "```typescript\nfunction add(a: number): number\n```\nAdds.")))
        assertEquals("function add(a: number): number\nAdds.", h?.text)
    }

    @Test fun inlineFenceKeepsItsCode() {
        assertEquals("```ts add(a)```", LspClient.parseHover(mapOf("contents" to "```ts add(a)```"))?.text)
    }

    @Test fun fenceTagsWithSymbolsAreDropped() {
        for (tag in listOf("c++", "objective-c", "c#", "")) {
            assertEquals("int f()", LspClient.parseHover(mapOf("contents" to "```" + tag + "\nint f()\n```"))?.text)
        }
    }

    @Test fun plainTextIsUnchanged() {
        assertEquals("x: int", LspClient.parseHover(mapOf("contents" to "x: int"))?.text)
    }

    @Test fun fenceOnlyContentIsNoHover() {
        assertNull(LspClient.parseHover(mapOf("contents" to mapOf("kind" to "markdown", "value" to "```\n```"))))
    }
}
