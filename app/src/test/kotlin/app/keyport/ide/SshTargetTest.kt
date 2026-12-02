package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class SshTargetTest {
    @Test fun plain() { val t = SshTarget.parse("me@host.example")!!; assertEquals("me", t.user); assertEquals("host.example", t.host); assertEquals(22, t.port); assertEquals("host.example:22", t.hostPort) }
    @Test fun withPort() { assertEquals(2222, SshTarget.parse("me@10.0.0.5:2222")!!.port) }
    @Test fun ipv6Bracketed() { val t = SshTarget.parse("me@[::1]:2200")!!; assertEquals("::1", t.host); assertEquals(2200, t.port); assertEquals("[::1]:2200", t.hostPort) }
    @Test fun ipv6BracketedDefaultPort() { val t = SshTarget.parse("me@[fe80::1]")!!; assertEquals(22, t.port) }
    @Test fun ipv6BareIsRejected() { assertNull(SshTarget.parse("me@::1")); assertNull(SshTarget.parse("me@fe80::1:22")) }
    @Test fun badPortIsRejected() { assertNull(SshTarget.parse("me@host:abc")); assertNull(SshTarget.parse("me@host:")); assertNull(SshTarget.parse("me@host:0")); assertNull(SshTarget.parse("me@host:65536")); assertNull(SshTarget.parse("me@host:99999999999")) }
    @Test fun missingPartsAreRejected() { assertNull(SshTarget.parse("host")); assertNull(SshTarget.parse("@host")); assertNull(SshTarget.parse("me@")); assertNull(SshTarget.parse("me@[::1")); assertNull(SshTarget.parse("me@host name")) }
    @Test fun savedTargetRoundTrips() { val t = SshTarget.parse("me@[::1]:22")!!; assertEquals("me@" + t.hostPort, "me@[::1]:22") }
}
