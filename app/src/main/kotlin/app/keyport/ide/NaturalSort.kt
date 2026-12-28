package app.keyport.ide

/**
 * Sort order for lines that carry NUMBERS INSIDE TEXT: `item2` before `item10`, `v1.9` before `v1.10`, `step 2` before
 * `step 10`.
 *
 * The alphabetical sort puts `item10` before `item2` because `1` sorts before `2`, and the numeric sort only understands
 * lines that are a number and nothing else. A reader looking at a version list, a numbered set of steps or a pile of
 * generated filenames wants the numbers read as numbers and the text around them read as text.
 *
 * THE RULES, because a natural sort is only useful if it is predictable:
 *  - a run of digits compares as a NUMBER, so leading zeros do not matter and `007` equals `7`;
 *  - a run of other characters compares CASE-INSENSITIVELY, the rule the alphabetical sort already follows;
 *  - when one line runs out first it sorts before the longer one (`item` before `item2`);
 *  - a tie falls back to the exact text, so the order is total and a second run changes nothing.
 */
object NaturalSort {
    fun compare(a: String, b: String): Int {
        var i = 0
        var j = 0
        while (i < a.length && j < b.length) {
            val ca = a[i]
            val cb = b[j]
            if (ca.isDigit() && cb.isDigit()) {
                val sa = digitRun(a, i)
                val sb = digitRun(b, j)
                val na = sa.trimStart('0').ifEmpty { "0" }
                val nb = sb.trimStart('0').ifEmpty { "0" }
                val byNumber = if (na.length != nb.length) na.length - nb.length else na.compareTo(nb)
                if (byNumber != 0) return byNumber
                i += sa.length
                j += sb.length
                continue
            }
            val la = ca.lowercaseChar()
            val lb = cb.lowercaseChar()
            if (la != lb) return la.compareTo(lb)
            i++
            j++
        }
        val byLength = (a.length - i) - (b.length - j)
        if (byLength != 0) return byLength
        return a.compareTo(b)
    }

    private fun digitRun(s: String, from: Int): String {
        var k = from
        while (k < s.length && s[k].isDigit()) k++
        return s.substring(from, k)
    }

    /** [lines] in natural order; stable, so equal lines keep the order they came in. */
    fun sort(lines: List<String>): List<String> = lines.sortedWith { x, y -> compare(x, y) }
}
