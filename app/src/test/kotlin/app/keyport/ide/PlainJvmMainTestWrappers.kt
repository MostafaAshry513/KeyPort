package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The three property tests here are objects with a `main`, so nothing in `testDebugUnitTest` ran them: their properties
 * were only ever checked by whoever ran them by hand. Each `main` now delegates to a `run()` that returns the failure
 * count, so these wrappers put all three in the build without a process exit taking a test worker down with them.
 *
 * They cannot be run as separate JavaExec tasks: those tasks resolve `debugUnitTestRuntimeClasspath`, which an Android
 * project cannot hand to a plain JVM consumer, and MdPreview reaches `android.util.Log`, so it needs the unit-test
 * runtime and not a bare JVM.
 */
class MarkdownRendererJUnitTest {
    @Test
    fun everyFixturePasses() = assertNoFailures("MarkdownRendererTest", MarkdownRendererTest.run())
}

class MarkdownMemoDiffJUnitTest {
    @Test
    fun everyFixturePasses() = assertNoFailures("MarkdownMemoDiffTest", MarkdownMemoDiffTest.run())
}

class MdPreviewJUnitTest {
    @Test
    fun everyFixturePasses() = assertNoFailures("MdPreviewTest", MdPreviewTest.run())
}

private fun assertNoFailures(name: String, failures: Int) =
    assertEquals("$name reported $failures failing checks", 0L, failures.toLong())
