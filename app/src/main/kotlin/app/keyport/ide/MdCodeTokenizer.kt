package app.keyport.ide

import org.eclipse.tm4e.core.grammar.IGrammar
import org.eclipse.tm4e.core.grammar.IStateStack
import java.time.Duration

/**
 * WHAT THE GRAMMAR SAYS ABOUT A FENCED BLOCK, in the pane's own terms.
 *
 * This is the adapter, and it is deliberately thin: it walks the block a line at a time, carries the grammar's state
 * from one line to the next, and turns every token into an [MdCodeSpan] whose colour is a palette slot. Nothing here
 * draws, nothing here knows about Compose, and nothing here decides a colour - the pane asks the theme for the slot at
 * draw time, because the theme can change while the pane is open.
 *
 * THE STATE STACK IS THE WHOLE TRICK. A block is tokenized line by line, and a line only knows it is still inside a
 * comment or a string because the previous line handed it that state. Tokenizing each line on its own - which is what a
 * first version does, and what looks right on a two-line example - loses the block comment on its second line and the
 * multi-line string on its second line. So the state is threaded, and the first line is the only one without a
 * predecessor.
 *
 * A LINE THAT RAN OUT OF TIME IS NOT A LINE THAT HAS NO TOKENS. `isStoppedEarly()` says the tokenizer hit its limit
 * partway through the line; the tokens it did produce are still used, and the count of such lines comes back with the
 * spans so the caller can say so instead of pretending the block was coloured.
 */
object MdCodeTokenizer {

    /** A block's spans, and how many of its lines the tokenizer had to give up on. */
    data class Tokenized(val spans: List<MdCodeSpan>, val stoppedEarly: Int)

    /**
     * The time one line may take. A preview redraws on scroll, so a pathological line must not hold the frame.
     *
     * FIFTY, NOT TWENTY, AND THE NUMBER IS MEASURED RATHER THAN CHOSEN. Against the java grammar this app ships, on a
     * JVM, an ordinary line of a class declaration tokenized in 20.6 ms once the grammar was warm - so a 20 ms budget
     * reported "stopped early" on a normal line and the block would have been coloured in part. The first line of the
     * first block costs about 148 ms because the grammar compiles its regular expressions on first use, and no per-line
     * budget should be set to cover that: it happens once per language per process and the pane recovers on the next
     * line.
     */
    val PER_LINE: Duration = Duration.ofMillis(50)

    /** A line this short cannot hold a frame, so a stop on it is the machine's load rather than the line's cost. */
    private const val SHORT_LINE = 200

    /** The budget used for the second pass over a short line that stopped early: effectively no budget. */
    private val NO_BUDGET: Duration = Duration.ofSeconds(30)

    fun tokenize(grammar: IGrammar, code: String, perLine: Duration = PER_LINE): Tokenized {
        if (code.isEmpty()) return Tokenized(emptyList(), 0)
        val raw = ArrayList<MdCodeSpan>()
        var state: IStateStack? = null
        var stopped = 0
        var offset = 0
        // KEEP THE SEPARATOR: splitting on '\n' drops it, and every token after the first line would otherwise be
        // reported one character early per line - the drift a reader sees as a colour that starts one letter late.
        val lines = code.split("\n")
        for ((i, line) in lines.withIndex()) {
            var result = if (state == null) grammar.tokenizeLine(line) else grammar.tokenizeLine(line, state, perLine)
            // A SHORT LINE THAT STOPPED EARLY IS THE MACHINE, NOT THE LINE. The per-line budget protects the frame from a
            // pathological line; a line of a few dozen characters cannot be pathological, so when one stops early under load
            // (measured 28 Dec 2026: load average 14-16 while the device walk ran, a three-line class declaration reported
            // stoppedEarly=1) the line is tokenized once more without a budget. The budget still applies to every long line,
            // and to the first pass of every line, so a genuinely pathological line still stops.
            if (result.isStoppedEarly() && line.length <= SHORT_LINE) {
                result = if (state == null) grammar.tokenizeLine(line) else grammar.tokenizeLine(line, state, NO_BUDGET)
            }
            if (result.isStoppedEarly()) stopped++
            for (token in result.getTokens()) {
                val start = token.getStartIndex()
                val end = token.getEndIndex()
                if (end > start) raw.add(MdCodeSpan(offset + start, offset + end, slotOf(token.getScopes())))
            }
            state = result.getRuleStack()
            offset += line.length
            if (i < lines.size - 1) offset += 1
        }
        return Tokenized(MdCodeSpans.normalise(raw, code.length), stopped)
    }

    /**
     * THE SLOT A TOKEN IS DRAWN IN, from the deepest scope it carries.
     *
     * A token's scopes are a path from the outermost to the innermost - `source.kotlin`, `string.quoted.double.kotlin`,
     * `punctuation.definition.string.begin.kotlin` - and the innermost is the specific thing being drawn. Reading from
     * the end means the punctuation that opens a string is punctuation rather than a string, which is what the editor
     * next door shows. The first scope the table knows wins; if none is known the token is plain.
     */
    fun slotOf(scopes: List<String>): Int {
        for (i in scopes.indices.reversed()) {
            val slot = MdCodeSpans.indexFor(scopes[i])
            if (slot != MdCodeSpans.PLAIN) return slot
        }
        return MdCodeSpans.PLAIN
    }
}
