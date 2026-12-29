package app.keyport.ide

import kotlin.random.Random

/**
 * Shuffle the selected lines, keeping the block's blank lines where they belong.
 *
 * THE ONE ORDER THE OTHER SORTS CANNOT GIVE. `Sort Lines Ascending` and its siblings answer "what order does this list
 * have"; a reader building a quiz, picking a sample, or breaking up an alphabetical list that is too obviously
 * alphabetical wants the order the list does NOT have. On a phone the alternatives are a spreadsheet's random sort or
 * retyping.
 *
 * THE SEED IS A PARAMETER, which is the whole reason this is testable: a shuffle with a fixed seed is a deterministic
 * permutation, so the test can assert that the MULTISET is preserved (nothing lost, nothing invented), that the same seed
 * gives the same order, and that two seeds usually differ - none of which a `Random.Default` call could be asked.
 *
 * BLANK LINES ARE NOT ITEMS and stay at the END, the same rule the other block sorts follow: they separate items rather
 * than being items, and shuffling them into the middle would break the block's shape.
 *
 * Fewer than two non-blank lines answers null, and so does a shuffle that happens to reproduce the input - the caller
 * refuses rather than rewriting a block with itself.
 */
object ShuffleLines {
    fun shuffle(lines: List<String>, seed: Int): List<String>? {
        val items = lines.filter { it.isNotBlank() }
        val blanks = lines.filter { it.isBlank() }
        if (items.size < 2) return null
        val out = items.toMutableList()
        val random = Random(seed)
        // FISHER-YATES, BACKWARDS, which is the form that is uniform: every permutation is equally likely.
        for (i in out.indices.reversed()) {
            val j = random.nextInt(i + 1)
            val t = out[i]; out[i] = out[j]; out[j] = t
        }
        if (out == items) return null
        return out + blanks
    }
}
