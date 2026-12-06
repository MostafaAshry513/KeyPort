package app.keyport.ide

import java.lang.reflect.Field
import java.util.Collections
import java.util.IdentityHashMap

/**
 * Names the idling terms that are keeping a compose rule from settling, without touching product code.
 *
 * The five booleans are the ones ComposeIdlingResource already computes (ComposeIdlingResource.android.kt:38-42):
 * hadAwaitersOnMainClock, hadSnapshotChanges, hadRecomposerChanges, hadPendingSetContent, hadPendingMeasureLayout.
 * isIdleNow is false while any of them is true. Reading them from outside says which one it is.
 *
 * The instance is reached by reflection from the rule, because it is private: rule -> environment -> idling strategy
 * -> ComposeIdlingResource. A bounded breadth-first walk over fields, matched by class name, so a field rename in the
 * compose library does not silently produce a false reading - it produces target=NOT_FOUND, which is a reading too.
 *
 * The dump is a daemon thread started at @Before and fired at T+40s, because the timeout is 60s and a hung class
 * loses its stdout. It also carries the test thread's own top frames, which say whether that thread is spinning in
 * the idle loop or draining the looper.
 */
internal object KpIdle {
    private val TERMS = listOf(
        "hadAwaitersOnMainClock",
        "hadSnapshotChanges",
        "hadRecomposerChanges",
        "hadPendingSetContent",
        "hadPendingMeasureLayout",
    )

    @JvmStatic
    fun watch(rule: Any, cls: String) {
        val testThread = Thread.currentThread()
        val t = Thread({
            try {
                Thread.sleep(40_000L)
            } catch (e: InterruptedException) {
                return@Thread
            }
            val line = try {
                val stack = testThread.stackTrace
                val method = stack.firstOrNull { it.className.startsWith("app.keyport.ide.") }
                    ?.let { it.className.substringAfterLast('.') + "." + it.methodName } ?: "?"
                val frames = stack.take(12)
                    .joinToString(" <- ") { it.className.substringAfterLast('.') + "." + it.methodName + ":" + it.lineNumber }
                "KPIDLE class=$cls method=$method thread=${testThread.name} state=${testThread.state} " +
                    probe(rule) + " wall=${System.currentTimeMillis()} stack=$frames"
            } catch (e: Throwable) {
                "KPIDLE class=$cls THREW ${e::class.java.name}: ${e.message} wall=${System.currentTimeMillis()}"
            }
            write(line)
        }, "kp-idle-watchdog")
        t.isDaemon = true
        t.start()
    }

    @JvmStatic
    fun terms(rule: Any): String = probe(rule)

    private fun probe(rule: Any): String {
        val target = find(rule, "ComposeIdlingResource") ?: return "target=NOT_FOUND"
        return TERMS.joinToString(" ") { it + "=" + readBoolean(target, it) }
    }

    /** Breadth-first over fields, matched by class name, depth 8, cycles cut by identity. */
    private fun find(root: Any, want: String): Any? {
        val seen: MutableSet<Any> = Collections.newSetFromMap(IdentityHashMap())
        var frontier = listOf(root)
        repeat(8) {
            val next = ArrayList<Any>()
            for (o in frontier) {
                if (!seen.add(o)) continue
                for (f in fields(o.javaClass)) {
                    val v = try {
                        f.isAccessible = true
                        f.get(o)
                    } catch (e: Throwable) {
                        null
                    } ?: continue
                    val name = v.javaClass.name
                    if (name.contains(want)) return v
                    if (name.startsWith("androidx.compose") || name.startsWith("androidx.test") ||
                        name.startsWith("org.robolectric") || name.startsWith("app.keyport")
                    ) {
                        next.add(v)
                    }
                }
            }
            frontier = next
            if (frontier.isEmpty()) return null
        }
        return null
    }

    private fun fields(c: Class<*>): List<Field> {
        val out = ArrayList<Field>()
        var k: Class<*>? = c
        while (k != null && k != Any::class.java) {
            for (f in k.declaredFields) {
                if (f.isSynthetic || java.lang.reflect.Modifier.isStatic(f.modifiers)) continue
                out.add(f)
            }
            k = k.superclass
        }
        return out
    }

    private fun readBoolean(o: Any, name: String): String {
        var k: Class<*>? = o.javaClass
        while (k != null && k != Any::class.java) {
            try {
                val f = k.getDeclaredField(name)
                f.isAccessible = true
                return f.get(o).toString()
            } catch (e: NoSuchFieldException) {
                k = k.superclass
            } catch (e: Throwable) {
                return "THREW(" + e::class.java.simpleName + ")"
            }
        }
        return "ABSENT"
    }

    private fun write(line: String) {
        println(line)
        try {
            val f = java.io.File(System.getenv("GITHUB_WORKSPACE") ?: ".", "arm-status/kp-idleterms.txt")
            f.parentFile?.mkdirs()
            f.appendText(line + "\n")
        } catch (e: Throwable) {
            println("KPIDLE_WRITE_FAILED ${e::class.java.name}: ${e.message}")
        }
    }
}
