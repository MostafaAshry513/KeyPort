package app.keyport.ide

/**
 * The date and time a note, a changelog line or a log entry starts with, as text.
 *
 * THE CLOCK IS NOT READ HERE. The caller hands in the fields, so the shape of the stamp is a pure function a JVM test
 * can pin down without freezing time: `2026-12-28` and `2026-12-28 03:05`. That is the ISO order (year first, so a
 * column of stamps sorts by itself), zero-padded to a fixed width so the columns line up, and with a space - not a
 * `T` - because this text goes into prose, not into a machine-parsed timestamp.
 */
object StampText {
    fun date(year: Int, month: Int, day: Int): String = pad(year, 4) + "-" + pad(month, 2) + "-" + pad(day, 2)

    fun dateTime(year: Int, month: Int, day: Int, hour: Int, minute: Int): String =
        date(year, month, day) + " " + pad(hour, 2) + ":" + pad(minute, 2)

    private fun pad(v: Int, width: Int): String {
        val s = v.toString()
        if (s.length >= width) return s
        return "0".repeat(width - s.length) + s
    }
}
