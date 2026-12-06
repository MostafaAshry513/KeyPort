package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * PROBE, not a test. It asserts nothing on purpose: a green probe carrying a non-empty registry is the result we
 * want. It creates the compose rule and asks for idle WITHOUT calling setContent, so any root it finds registered
 * belongs to an earlier class in the same sandbox. Prints go to the JUnit XML system-out.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun probe() {
        println("PROBE begin")
        runCatching {
            val cls = Class.forName("androidx.compose.ui.test.ComposeRootRegistry")
            println("PROBE class=${cls.name}")
            cls.declaredFields.forEach { f ->
                runCatching { f.isAccessible = true; println("PROBE field ${f.name} = ${f.get(null)}") }
                    .onFailure { println("PROBE field ${f.name} unreadable: ${it::class.java.simpleName}") }
            }
            cls.declaredMethods.filter { it.name.contains("root", ignoreCase = true) || it.name.contains("idle", ignoreCase = true) }
                .forEach { m ->
                    runCatching { m.isAccessible = true; println("PROBE method ${m.name}() = ${m.invoke(null)}") }
                        .onFailure { println("PROBE method ${m.name} unreadable: ${it::class.java.simpleName}") }
                }
        }.onFailure { println("PROBE registry reflection failed: ${it::class.java.name}: ${it.message}") }
        val t0 = System.currentTimeMillis()
        val idle = runCatching { rule.waitForIdle() }
        println("PROBE waitForIdle success=${idle.isSuccess} elapsedMs=${System.currentTimeMillis() - t0} error=${idle.exceptionOrNull()?.let { it::class.java.name + ": " + it.message }}")
        println("PROBE end")
    }

    /** Second probe: the smallest real composition. Idle or not, it prints; it asserts nothing. */
    @Test fun trivialContentIdles() {
        println("PROBE2 begin")
        val t0 = System.currentTimeMillis()
        val set = runCatching { rule.setContent { androidx.compose.material3.Text("x") } }
        println("PROBE2 setContent success=${set.isSuccess} elapsedMs=${System.currentTimeMillis() - t0} error=${set.exceptionOrNull()?.let { it::class.java.name + ": " + it.message }}")
        val idle = runCatching { rule.waitForIdle() }
        println("PROBE2 waitForIdle success=${idle.isSuccess} elapsedMs=${System.currentTimeMillis() - t0} error=${idle.exceptionOrNull()?.let { it::class.java.name + ": " + it.message }}")
        println("PROBE2 end")
    }
}
