package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class Ux1Test {
    @Test fun nulByteIsBinary() = assertTrue(LargeOpen.looksBinary(byteArrayOf(80, 75, 3, 4, 0, 1)))

    @Test fun mostlyControlBytesAreBinary() = assertTrue(LargeOpen.looksBinary(ByteArray(100) { if (it % 2 == 0) 2 else 65 }))

    @Test fun plainAndUtf8TextIsNotBinary() {
        assertFalse(LargeOpen.looksBinary("hello\tworld\r\nline 2\n\u0645\u0631\u062d\u0628\u0627".toByteArray()))
        assertFalse(LargeOpen.looksBinary(ByteArray(0)))
    }

    @Test fun showWelcomeRoundTripsAndDefaultsOn() {
        assertTrue(Settings().showWelcome)
        val off = Settings(showWelcome = false)
        val back = SettingsCodec.parse(off.toJson(), Settings()).settings
        assertFalse(back.showWelcome)
        assertTrue(SettingsCodec.parse("{}", Settings()).settings.showWelcome)
        assertTrue(SettingsCodec.parse("{\"showWelcome\": \"no\"}", Settings()).warnings.any { it.startsWith("showWelcome") })
        // THE PREVIEW FLAG IS A SETTING LIKE ANY OTHER, and this is the only place that question is asked: it defaults to off,
        // a settings.json that never mentions it leaves it off, and a true survives the round trip. The round trip is what
        // caught the missing comma in toJson - the blob did not parse, so showWelcome came back as its default.
        assertFalse(Settings().renamePreview)
        assertFalse(SettingsCodec.parse("{}", Settings()).settings.renamePreview)
        assertTrue(SettingsCodec.parse(Settings(renamePreview = true).toJson(), Settings()).settings.renamePreview)
        assertTrue(SettingsCodec.parse("{\"renamePreview\": \"yes\"}", Settings()).warnings.any { it.startsWith("renamePreview") })
    }
}
