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
    }
}
