package app.keyport.ide

/**
 * WHICH TEST IS THE CARET IN, AND WHAT IS ITS PYTEST NODE ID.
 *
 * Running one test is a daily Python loop - far more often than running a whole file - and until now the app could only
 * run the file, or make the reader type the node id in the terminal. The id has to be exact or pytest collects something
 * else, so the rule is written down here and asserted in [PyTestTargetTest] rather than guessed at the call site.
 *
 * THE ID FORMS, AND WHY EACH ONE:
 *  - a test at module level is `path::test_name`. That is what pytest's collector builds for a function it finds at the
 *    top level, and it runs that function and nothing else.
 *  - a test inside a class is `path::ClassName::test_name`, with the class name as the source spells it and NO angle
 *    brackets. A class pytest does not collect is not a node id at all, so a class whose name does not start with `Test`
 *    (pytest's default `python_classes = Test*`) is refused here with that reason instead of producing an id that
 *    collects nothing.
 *  - a nested class is refused. pytest does not collect a class inside a class by default, so `path::Outer::Inner::test`
 *    is an id for something the collector never sees; the refusal names it and points at the file run.
 *  - a parametrised test gets the id WITHOUT a `[param]` suffix. `path::TestX::test_y` makes pytest expand that one test
 *    into every parametrisation it declares, which is what a reader pressing "run this test" means; naming a single
 *    parametrisation would require an id that only exists after collection.
 *
 * THE ENCLOSING TEST IS THE NEAREST `def test_` WALKING OUTWARD, not the first one above the caret: a helper defined
 * below a test, or a second test below the first, both make "the first def above me" the wrong answer. The walk keeps the
 * smallest indentation seen so far and accepts a `def` only when it is further left than everything under it.
 */
object PyTestTarget {

    /** [cls] is null for a module-level test; [nodeId] is what goes after `path::`. */
    data class Target(val nodeId: String, val name: String, val cls: String?)
    data class Result(val target: Target?, val reason: String)

    private fun indentOf(line: String): Int = line.takeWhile { it == ' ' || it == '\t' }.length
    private fun isDef(t: String): Boolean = t.startsWith("def ") || t.startsWith("async def ")
    private fun isClass(t: String): Boolean = t.startsWith("class ")

    private fun nameOf(t: String, keyword: String): String {
        val rest = t.substringAfter(keyword).trimStart()
        val name = rest.takeWhile { it.isLetterOrDigit() || it == '_' }
        return name
    }

    /** The name of the first parameter a `def` or `class` line declares, which is the class's own name too. */
    private fun className(t: String): String = t.removePrefix("class ").trimStart().takeWhile { it.isLetterOrDigit() || it == '_' }

    /**
     * The collected test class the caret is inside, for running a whole Test* class (`path::ClassName`). Walks upward
     * for the nearest class declaration as [find] does for the nearest def; a class not named Test* is refused with
     * the same reason, and a Test* class nested inside another class is refused (pytest does not collect it). An
     * earlier top-level class above this one is not an enclosing class: only the nearest line at a smaller indent
     * than the found class decides, so two sibling Test classes both work.
     */
    fun findClass(source: String, caretLine: Int): Result {
        val lines = source.split('\n')
        if (lines.isEmpty()) return Result(null, "the buffer is empty")
        var i = (caretLine.coerceAtLeast(0)).coerceAtMost(lines.size - 1)
        var minIndent = Int.MAX_VALUE
        var clsLine = -1
        var clsName = ""
        var clsIndent = 0
        while (i >= 0) {
            val raw = lines[i]
            val t = raw.trim()
            if (t.isNotEmpty() && !t.startsWith("#")) {
                val ind = indentOf(raw)
                if (isClass(t) && ind < minIndent) {
                    clsLine = i; clsName = className(t); clsIndent = ind
                    break
                }
                if (ind < minIndent) minIndent = ind
            }
            i--
        }
        if (clsLine < 0) return Result(null, "the caret is not inside a class")
        if (!clsName.startsWith("Test")) {
            return Result(null, "the nearest class is '$clsName', which pytest does not collect (python_classes is Test* by default)")
        }
        var k = clsLine - 1
        while (k >= 0) {
            val raw = lines[k]
            val t = raw.trim()
            if (t.isNotEmpty() && !t.startsWith("#")) {
                val ind = indentOf(raw)
                if (ind < clsIndent) {
                    if (isClass(t)) return Result(null, "'$clsName' is nested inside '${className(t)}', and pytest does not collect a class inside a class")
                    break
                }
            }
            k--
        }
        return Result(Target(clsName, clsName, clsName), "")
    }

    fun find(source: String, caretLine: Int): Result {
        val lines = source.split('\n')
        if (lines.isEmpty()) return Result(null, "the buffer is empty")
        var i = (caretLine.coerceAtLeast(0)).coerceAtMost(lines.size - 1)

        // 1. the nearest def that encloses the caret.
        var minIndent = Int.MAX_VALUE
        var defLine = -1
        var defName = ""
        var defIndent = 0
        while (i >= 0) {
            val raw = lines[i]
            val t = raw.trim()
            if (t.isNotEmpty() && !t.startsWith("#")) {
                val ind = indentOf(raw)
                if (isDef(t) && ind < minIndent) {
                    defLine = i; defName = nameOf(t, if (t.startsWith("async def ")) "async def " else "def "); defIndent = ind
                    break
                }
                if (ind < minIndent) minIndent = ind
            }
            i--
        }
        if (defLine < 0) return Result(null, "the caret is not inside a function")
        if (!defName.startsWith("test")) {
            return Result(null, "the nearest function is '$defName', not a test (pytest collects test*)")
        }

        // 2. the class it lives in, if any, and whether that class is itself nested.
        var j = defLine - 1
        var innerIndent = Int.MAX_VALUE
        var clsLine = -1
        var clsName = ""
        var clsIndent = 0
        while (j >= 0) {
            val raw = lines[j]
            val t = raw.trim()
            if (t.isNotEmpty() && !t.startsWith("#")) {
                val ind = indentOf(raw)
                if (isClass(t) && ind < innerIndent) { clsLine = j; clsName = className(t); clsIndent = ind; break }
                if (ind < innerIndent) innerIndent = ind
            }
            j--
        }
        if (clsLine < 0) return Result(Target(defName, defName, null), "")

        // 3. a class inside that class is not a node pytest can collect.
        var k = clsLine - 1
        var outerIndent = Int.MAX_VALUE
        while (k >= 0) {
            val raw = lines[k]
            val t = raw.trim()
            if (t.isNotEmpty() && !t.startsWith("#")) {
                val ind = indentOf(raw)
                if (isClass(t) && ind < outerIndent) {
                    return Result(null, "'$clsName' is nested inside '${className(t)}', and pytest does not collect a class inside a class")
                }
                if (ind < outerIndent) outerIndent = ind
            }
            k--
        }
        if (!clsName.startsWith("Test")) {
            return Result(null, "the enclosing class is '$clsName', which pytest does not collect (python_classes is Test* by default)")
        }
        return Result(Target("$clsName::$defName", defName, clsName), "")
    }
}
