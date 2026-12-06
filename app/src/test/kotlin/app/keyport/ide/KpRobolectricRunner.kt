package app.keyport.ide

import org.junit.runners.model.FrameworkMethod
import org.robolectric.RobolectricTestRunner
import org.robolectric.internal.bytecode.Sandbox
import java.io.File
import java.lang.reflect.Method

/**
 * Applies the global snapshot once per test method, after Robolectric's Android environment is up and before any
 * JUnit rule is built, and records that it did so.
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
 *
 * THE RECORD IS THE TREATMENT'S PROOF OF LIFE, AND IT IS WRITTEN FROM HOST CODE ON PURPOSE. A declared treatment that
 * is silently not applied is the failure mode this file exists to make impossible: the workflow deletes
 * arm-status/kp-runner.txt before the test step, and a later step compares the per-class method counts in this file to
 * the per-class testcase counts in the XML. A class that ran tests with no KPRUNNER lines fails the build.
 * The write lives here rather than inside KpFlush because this class is defined by the host loader while KpFlush's
 * body runs in the Robolectric sandbox; a sandbox write lands wherever the sandbox's notion of the working directory
 * points, which is how the earlier probe files went missing from the artifact.
 */
class KpRobolectricRunner(testClass: Class<*>) : RobolectricTestRunner(testClass) {

    companion object {
        private val lock = Any()

        @Volatile
        private var announced = false

        /**
         * Where the record goes. GITHUB_WORKSPACE when it is set and really is the checkout, otherwise the first
         * directory at or above the process working directory that holds .github/workflows/build.yml (a Gradle test
         * worker runs in the module directory, so that walk reaches the repo root). Null when neither is found, which
         * is printed rather than swallowed: a silent fall back to a relative path is how evidence ends up in a
         * directory nobody uploads.
         */
        private fun runnerLog(): File? {
            val fromEnv = System.getenv("GITHUB_WORKSPACE")?.takeIf { it.isNotBlank() }?.let { File(it) }
            val root = when {
                fromEnv != null && File(fromEnv, ".github/workflows/build.yml").isFile -> fromEnv
                else -> generateSequence(File("").absoluteFile) { it.parentFile }
                    .firstOrNull { File(it, ".github/workflows/build.yml").isFile }
            } ?: return null
            return File(root, "arm-status/kp-runner.txt")
        }

        private fun record(line: String) {
            println(line)
            try {
                val f = runnerLog()
                if (!announced) {
                    announced = true
                    println("KPRUNNER_FILE ${f?.absolutePath ?: "UNRESOLVED"} from=${File("").absolutePath}")
                }
                if (f == null) return
                synchronized(lock) {
                    f.parentFile?.mkdirs()
                    f.appendText(line + "\n")
                }
            } catch (e: Throwable) {
                println("KPRUNNER_WRITE_FAILED ${e::class.java.name}: ${e.message}")
            }
        }
    }

    override fun beforeTest(sandbox: Sandbox, method: FrameworkMethod, bootstrappedMethod: Method) {
        super.beforeTest(sandbox, method, bootstrappedMethod)
        // The fully qualified name, because the gate joins these lines to the XML by the testcase classname attribute
        // and a simple name would collide the moment two packages hold a class of the same name.
        val fqcn = try {
            getTestClass().javaClass.name
        } catch (e: Throwable) {
            "<unknown:${e::class.java.name}>"
        }
        // Resolve the SANDBOX copy of KpFlush and invoke it reflectively. A direct call from this file would resolve
        // through the host loader, because a class reference is resolved by the defining loader of the referencing
        // class - and this runner is defined by the host. bootstrappedClass returns the sandbox-loaded equivalent, so
        // the invoked run() is sandbox code and its own reference to Snapshot resolves through the sandbox loader.
        val flushLine = try {
            val cl: Class<*> = sandbox.bootstrappedClass<Any>(KpFlush::class.java)
            cl.getMethod("run", String::class.java).invoke(null, "$fqcn#${method.name}") as? String
        } catch (e: Throwable) {
            "KPFLUSH_RUNNER_FAILED ${e::class.java.name}: ${e.message}"
        }
        record("KPRUNNER class=$fqcn method=${method.name}")
        flushLine?.let { record(it) }
        // THE IN-LOOP FLUSH. The flush above runs before any rule is built, and the composition's first frame has not
        // authored its pending set yet, so four tests used to spin for 60s each outside its reach. This arms an Espresso
        // IdlingResource that applies the snapshot from inside the wait loop, tagged with the method, and writes its
        // first call and first flush to arm-status/kp-idle.txt. The treatment gate requires that file.
        try {
            val idle: Class<*> = sandbox.bootstrappedClass<Any>(KpIdleFlush::class.java)
            idle.getMethod("arm", String::class.java).invoke(null, "$fqcn#${method.name}")
        } catch (e: Throwable) {
            record("KPRUNNER_IDLE_ARM_FAILED ${e::class.java.name}: ${e.message}")
        }
    }
}
