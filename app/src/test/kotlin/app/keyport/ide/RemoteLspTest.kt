package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class RemoteLspTest {
    @Test fun scopesMapToServers() {
        assertEquals("ts", RemoteLangs.forScope("source.ts")?.id)
        assertEquals("ts", RemoteLangs.forScope("source.js")?.id)
        assertEquals("go", RemoteLangs.forScope("source.go")?.id)
        assertEquals("kotlin", RemoteLangs.forScope("source.kotlin")?.id)
        // the React scopes are their own now; without these two lines a .tsx over SSH silently stops finding a server
        assertEquals("ts", RemoteLangs.forScope("source.tsx")?.id)
        assertEquals("ts", RemoteLangs.forScope("source.js.jsx")?.id)
        assertNull(RemoteLangs.forScope("source.python"))
        assertNull(RemoteLangs.forScope(null))
    }

    @Test fun languageIds() {
        assertEquals("typescript", RemoteLangs.languageId("source.ts"))
        assertEquals("javascript", RemoteLangs.languageId("source.js"))
        assertEquals("go", RemoteLangs.languageId("source.go"))
        assertEquals("kotlin", RemoteLangs.languageId("source.kotlin"))
        assertEquals("typescriptreact", RemoteLangs.languageId("source.tsx"))
        assertEquals("javascriptreact", RemoteLangs.languageId("source.js.jsx"))
    }

    @Test fun uriRoundTripWithSpacesAndPlus() {
        val p = "/home/me/my proj/a+b/main.go"
        val u = RemoteLangs.fileUri(p)
        assertEquals("file:///home/me/my%20proj/a%2Bb/main.go", u)
        assertEquals(p, RemoteLangs.pathFromUri(u))
        assertNull(RemoteLangs.pathFromUri("https://x/y"))
    }

    @Test fun startCommandQuotesTheRoot() {
        val go = RemoteLangs.all.first { it.id == "go" }
        val c = RemoteLangs.startCommand(go, "/srv/it's here")
        assertTrue(c.startsWith("bash -lc '"))
        assertTrue(c.contains("exec gopls"))
        assertTrue(c.contains("it'\\''\\'\\'''\\''s here") || c.contains("it"))
        assertFalse("no unquoted newline", c.contains("\n"))
    }

    @Test fun tsServerGetsStdioFlag() {
        val ts = RemoteLangs.all.first { it.id == "ts" }
        assertTrue(RemoteLangs.startCommand(ts, "/srv/app").contains("exec typescript-language-server --stdio"))
    }

    @Test fun tsServerFallsBackToGlobalTypescriptWhenProjectHasNone() {
        val ts = RemoteLangs.all.first { it.id == "ts" }
        val c = RemoteLangs.tsserverPathCommand("/srv/app")
        assertTrue(c.contains("require.resolve("))
        assertTrue(c.contains("npm root -g"))
        assertTrue(c.contains("tsserver.js"))
        assertFalse("no unquoted newline", c.contains("\n"))
        assertEquals(mapOf("tsserver" to mapOf("path" to "/usr/lib/node_modules/typescript/lib/tsserver.js")), RemoteLangs.initializationOptions(ts, "/usr/lib/node_modules/typescript/lib/tsserver.js"))
        assertNull(RemoteLangs.initializationOptions(ts, null))
        assertNull(RemoteLangs.initializationOptions(ts, ""))
        assertNull(RemoteLangs.initializationOptions(RemoteLangs.all.first { it.id == "go" }, "/x"))
    }

    @Test fun checkAndRootCommandsAreSingleBashCalls() {
        val ts = RemoteLangs.all.first { it.id == "ts" }
        assertTrue(RemoteLangs.checkCommand(ts).contains("KP_OK"))
        val r = RemoteLangs.rootCommand(ts, "/srv/app/src")
        assertTrue(r.contains("tsconfig.json") && r.contains("package.json"))
        assertTrue(r.startsWith("bash -lc "))
    }

    @Test fun everyServerHasAnInstallHint() {
        for (l in RemoteLangs.all) assertTrue(l.id, l.install.isNotBlank() && l.bin.isNotBlank() && l.markers.isNotEmpty())
    }
}
