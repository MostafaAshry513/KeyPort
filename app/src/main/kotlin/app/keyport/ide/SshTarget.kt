package app.keyport.ide

/** user@host[:port], where an IPv6 literal is written user@[::1]:22. Parsing is strict: a bad port is an error, never silently 22. */
class SshTarget(val user: String, val host: String, val port: Int) {
    /** The key used to pin the host key and to store the target. */
    val hostPort: String get() = (if (host.contains(':')) "[$host]" else host) + ":" + port

    companion object {
        const val USAGE = "Usage: ssh user@host[:port]   (IPv6: ssh user@[::1]:22; port 1-65535)"

        fun parse(t: String): SshTarget? {
            val at = t.indexOf('@')
            if (at <= 0) return null
            val user = t.substring(0, at)
            val rest = t.substring(at + 1)
            if (user.any { it.isWhitespace() } || rest.any { it.isWhitespace() }) return null
            val host: String
            val portText: String?
            if (rest.startsWith("[")) {
                val end = rest.indexOf(']')
                if (end < 0) return null
                host = rest.substring(1, end)
                val after = rest.substring(end + 1)
                portText = when {
                    after.isEmpty() -> null
                    after.startsWith(":") -> after.substring(1)
                    else -> return null
                }
                if (!host.contains(':')) return null
            } else {
                if (rest.count { it == ':' } > 1) return null // a bare IPv6 address needs brackets
                host = rest.substringBefore(":")
                portText = if (rest.contains(':')) rest.substringAfter(":") else null
            }
            if (host.isEmpty()) return null
            val port = if (portText == null) 22 else (portText.takeIf { p -> p.isNotEmpty() && p.all { it.isDigit() } && p.length <= 5 }?.toIntOrNull() ?: return null)
            if (port !in 1..65535) return null
            return SshTarget(user, host, port)
        }
    }
}
