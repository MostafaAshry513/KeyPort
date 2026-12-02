package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class SettingsAuditTest {
    @Test fun deepNestingIsAJsonErrorNotACrash() {
        val deep = "[".repeat(5000)
        try { MiniJson.parse(deep); fail("expected JsonError") } catch (e: MiniJson.JsonError) { /* ok */ }
        val r = SettingsCodec.parse(deep)
        assertTrue(r.warnings.single().startsWith("invalid JSON"))
        assertTrue(Tasks.parse(deep).issues.isNotEmpty())
    }

    @Test fun nestingUpToTheLimitStillParses() {
        val ok = "[".repeat(60) + "]".repeat(60)
        assertNotNull(MiniJson.parse(ok))
    }

    @Test fun blockCommentsAreAllowed() {
        val r = SettingsCodec.parse("/* header */ { /* x */ \"tabSize\": 3 /* y */ }")
        assertTrue(r.warnings.isEmpty()); assertEquals(3, r.settings.tabSize)
    }

    @Test fun unterminatedBlockCommentIsAnError() {
        assertTrue(SettingsCodec.parse("{ /* oops \"tabSize\": 3 }").warnings.single().startsWith("invalid JSON"))
    }

    @Test fun unknownOrBlankThemeFallsBackToTheDefaultTheme() {
        assertEquals("darcula", Settings(theme = "").sanitized().theme)
        assertEquals("darcula", Settings(theme = "dark").sanitized().theme)
        assertEquals("ayu-dark", Settings(theme = "ayu-dark").sanitized().theme)
        val r = SettingsCodec.parse("{\"theme\": \"nope\"}")
        assertEquals("darcula", r.settings.theme); assertTrue(r.warnings.single().startsWith("theme: unknown"))
    }

    @Test fun tabSizesUpToTheMaximumAreConsistent() {
        assertEquals(16, Settings(tabSize = 99).sanitized().tabSize)
        val old = IndentStyle.tabSize; val oldIns = IndentStyle.insertSpaces
        try {
            IndentStyle.insertSpaces = true; IndentStyle.tabSize = 12
            assertEquals(" ".repeat(12), IndentStyle.unit)
            assertEquals(12, IndentStyle.outdentChars(" ".repeat(20)))
        } finally { IndentStyle.tabSize = old; IndentStyle.insertSpaces = oldIns }
    }
}
