package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * A build.gradle file had no outline: languageFor answered nothing for "gradle", so Alt+O and the breadcrumb were empty
 * while the same tree coloured the file, named it Groovy in the status line and answered Ctrl+/ with "// ". The language
 * had become real in three tables and not in this one - the state Ruby was in before this file learned "rb".
 *
 * What a Gradle build file is navigated by is its tasks and the classes beside them. `dependencies {`, `android {` and
 * `plugins {` are configuration blocks, not names, so they are not symbols; `task clean(type: Delete) {` is a task
 * called clean, and `def bump() {` is a method.
 */
class SymbolOutlineGroovyTest {
    private fun outline(text: String, file: String = "build.gradle") = SymbolOutline.extract(text.trimIndent(), file)

    @Test fun groovyIsALanguageTheOutlineKnows() {
        assertEquals("groovy", SymbolOutline.languageFor("build.gradle"))
        assertEquals("groovy", SymbolOutline.languageFor("app/build.gradle"))
        assertEquals("groovy", SymbolOutline.languageFor("settings.gradle"))
        assertEquals("groovy", SymbolOutline.languageFor("scripts/deploy.groovy"))
        assertEquals("groovy", SymbolOutline.languageFor("x.gvy"))
    }

    @Test fun tasksClassesAndMethodsAreFoundAndBlocksAreNot() {
        val syms = outline(
            """
            plugins {
                id 'com.android.application'
            }

            android {
                compileSdk 34
                def buildStamp() {
                    return "1"
                }
            }

            task clean(type: Delete) {
                delete rootProject.buildDir
            }

            class Release {
                String name
            }
            """
        )
        assertEquals(
            listOf(
                Triple("buildStamp", "def", 1),
                Triple("clean", "task", 0),
                Triple("Release", "class", 0),
            ),
            syms.map { Triple(it.name, it.kind, it.level) },
        )
    }

    @Test fun aCommentedOutDefinitionIsNotASymbol() {
        val syms = outline(
            """
            // def oldTask() {
            /* task legacy { */
            def real() {
            }
            """
        )
        assertEquals(listOf("real"), syms.map { it.name })
    }
}
