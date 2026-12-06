package app.keyport.ide

import org.junit.runners.model.FrameworkMethod
import org.robolectric.RobolectricTestRunner
import org.robolectric.internal.bytecode.Sandbox
import java.lang.reflect.Method

/**
 * Applies the global snapshot once per test method, after Robolectric's Android environment is up and before any
 * JUnit rule is built.
 *
 * Why a runner and not @BeforeClass: @BeforeClass runs at SandboxTestRunner:277, BEFORE beforeTest at :279, and
 * beforeTest is where AndroidTestEnvironment.setUpApplicationState builds android.os.Looper. Touching the Compose
 * snapshot at @BeforeClass therefore initializes Looper outside Robolectric's setup; that static init throws
 * ExceptionInInitializerError and the class is poisoned for the whole JVM (NoClassDefFoundError at
 * ShadowPausedLooper:320, observed in kp-arm-solo-compose, run 47689246722). It only ever worked because 58 classes
 * had initialized Looper first, which made it useless for any filtered run of the compose classes alone.
 *
 * SandboxTestRunner:279 calls this inside sandbox.runOnMainThread with the Robolectric classloader installed, and
 * helperTestRunner.methodBlock - which builds the rules - is called afterwards at :284. So the flush here happens
 * once per method, after the environment exists, before every compose rule's entry idle at ComposeUiTest.android.kt:326.
 */
class KpFlushingRobolectricRunner(testClass: Class<*>) : RobolectricTestRunner(testClass) {
    override fun beforeTest(sandbox: Sandbox, method: FrameworkMethod, bootstrappedMethod: Method) {
        super.beforeTest(sandbox, method, bootstrappedMethod)
        // Resolve the SANDBOX copy of KpFlush and invoke it reflectively. A direct call from this file would resolve
        // through the host loader, because a class reference is resolved by the defining loader of the referencing
        // class - and this runner is defined by the host. bootstrappedClass returns the sandbox-loaded equivalent, so
        // the invoked run() is sandbox code and its own reference to Snapshot resolves through the sandbox loader.
        try {
            val cl: Class<*> = sandbox.bootstrappedClass<Any>(KpFlush::class.java)
            val label = try { getTestClass().javaClass.simpleName } catch (e: Throwable) { method.name }
            cl.getMethod("run", String::class.java).invoke(null, label)
        } catch (e: Throwable) {
            println("KPFLUSH_RUNNER_FAILED ${e::class.java.name}: ${e.message}")
        }
    }
}
