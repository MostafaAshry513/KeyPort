package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * A .php file had no outline either. Two things make PHP different from the languages this file already walks: `#` is
 * NOT a comment (`#[Attribute]` is PHP 8 code that starts a line, and skipping it the way the shell's `#` is skipped
 * would hide the class under it), and `function &name` returns by reference with the name still the name.
 */
class SymbolOutlinePhpTest {
    private fun outline(text: String, file: String = "index.php") = SymbolOutline.extract(text.trimIndent(), file)

    @Test fun phpIsALanguageTheOutlineKnows() {
        assertEquals("php", SymbolOutline.languageFor("index.php"))
        assertEquals("php", SymbolOutline.languageFor("app/Http/Controller.php"))
        assertEquals("php", SymbolOutline.languageFor("template.phtml"))
    }

    @Test fun namespacesClassesAndFunctionsAreFound() {
        val syms = outline(
            """
            <?php
            namespace App\Http;

            class User extends Model {
                public function name(): string {
                    return 'x';
                }
                protected static function &ref() {
                }
            }
            """
        )
        assertEquals(
            listOf(
                Triple("App\\Http", "namespace", 0),
                Triple("User", "class", 0),
                Triple("name", "function", 1),
                Triple("ref", "function", 1),
            ),
            syms.map { Triple(it.name, it.kind, it.level) },
        )
    }

    @Test fun anAttributeLineDoesNotHideTheClassUnderIt() {
        val syms = outline(
            """
            <?php
            #[Attribute]
            class Route {
            }
            """
        )
        assertEquals(listOf("Route"), syms.map { it.name })
    }

    @Test fun aCommentedOutFunctionIsNotASymbol() {
        val syms = outline(
            """
            <?php
            // function old_helper() {
            /* function legacy() { */
            function real() {
            }
            """
        )
        assertEquals(listOf("real"), syms.map { it.name })
    }
}
