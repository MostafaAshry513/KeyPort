package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** A stylesheet is navigated by its selectors, and a .css file was coloured with no breadcrumb at all. */
class SymbolOutlineCssTest {
    private val sheet = """/* a comment */
.card {
  color: red;
}

#main, .sidebar {
  display: flex;
}

@media (max-width: 600px) {
  .card {
    padding: 0;
  }
}

h1 {
  font-size: 2em;
}
"""

    @Test fun aStylesheetListsItsSelectors() {
        assertEquals(listOf(".card", "#main, .sidebar", ".card", "h1"), SymbolOutline.extract(sheet, "app.css").map { it.name })
        assertEquals(listOf("selector", "selector", "selector", "selector"), SymbolOutline.extract(sheet, "app.css").map { it.kind })
    }

    @Test fun anAtRuleIsNotASelector() {
        assertTrue(SymbolOutline.extract("@media print {\n}\n", "x.css").isEmpty())
        assertTrue(SymbolOutline.extract("@import url(x.css);\n", "x.css").isEmpty())
    }

    @Test fun aDeclarationIsNotASelector() {
        assertTrue(SymbolOutline.extract("  color: red;\n", "x.css").isEmpty())
    }
}
