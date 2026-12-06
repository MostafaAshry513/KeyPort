package app.keyport.ide

import io.github.rosemoe.sora.lang.diagnostic.DiagnosticRegion
import io.github.rosemoe.sora.text.Content

/**
 * Where the squiggles go: one region per diagnostic, over the identifier under the diagnostic's column,
 * or the single character at that column when it is not on an identifier.
 *
 * Pure Kotlin over the editor's own text, so the ranges the editor draws are asserted by a JVM test
 * (DiagnosticSpansTest) instead of by a person looking for a red underline on a screenshot.
 * [MainActivity.applyProblems] fills the editor's DiagnosticsContainer from exactly this list.
 */
object DiagnosticSpans {

    /** One region per diagnostic, in diagnostic order, as character offsets into [text]. */
    fun regions(text: Content, diags: List<Diag>): List<DiagnosticRegion> {
        val out = ArrayList<DiagnosticRegion>(diags.size)
        for (d in diags) {
            if (d.line >= text.lineCount) continue
            val line = text.getLineString(d.line)
            val col = d.col.coerceIn(0, line.length)
            var end = col
            while (end < line.length && (line[end].isLetterOrDigit() || line[end] == '_')) end++
            if (end == col) end = (col + 1).coerceAtMost(line.length)
            val a = text.getCharIndex(d.line, col)
            val b = text.getCharIndex(d.line, end)
            if (b > a) {
                out.add(DiagnosticRegion(a, b, if (d.severity == 1) DiagnosticRegion.SEVERITY_ERROR else DiagnosticRegion.SEVERITY_WARNING))
            }
        }
        return out
    }
}
