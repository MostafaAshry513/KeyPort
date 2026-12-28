package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * STRICT JSON PRETTY-PRINTING - the pure half of Edit: Format JSON.
 *
 * Scalar tokens (including 1.50, 1e10 and string escapes) are copied verbatim; whitespace is re-laid at two-space
 * indents; empty objects/arrays stay inline. Comments, trailing commas, bad numbers/escapes and trailing data are
 * refused with null rather than half-formatting the buffer.
 */
class JsonFormatTest {
    @Test fun anObjectAndNestedArrayAreIndentedWithTwoSpaces() {
        assertEquals(
            "{\n  \"a\": 1,\n  \"b\": [\n    true,\n    null,\n    \"x\"\n  ]\n}",
            JsonFormat.format("{\"a\":1,\"b\":[true,null,\"x\"]}"),
        )
    }

    @Test fun emptyContainersStayInline() {
        assertEquals("{}", JsonFormat.format(" { } "))
        assertEquals("[]", JsonFormat.format("[ ]"))
        assertEquals("{\n  \"a\": {},\n  \"b\": []\n}", JsonFormat.format("{\"a\":{},\"b\":[]}"))
    }

    @Test fun scalarTokensArePreservedNotReserialised() {
        val out = JsonFormat.format("{\"s\":\"a\\\\n\\\\u0041\",\"n\":1.50,\"e\":1e10,\"z\":-0}")!!
        assertEquals("{\n  \"s\": \"a\\\\n\\\\u0041\",\n  \"n\": 1.50,\n  \"e\": 1e10,\n  \"z\": -0\n}", out)
    }

    @Test fun aTopLevelArrayOfMixedValuesFormats() {
        assertEquals("[\n  1,\n  {\n    \"a\": 2\n  }\n]", JsonFormat.format("[1,{\"a\":2}]"))
    }

    @Test fun invalidJsonIsRefusedWithNull() {
        for (bad in listOf("", "{", "{\"a\":1,}", "{\"a\" 1}", "1 2", "\"unterminated", "\"\\x\"", "// comment\n{}", "{\"a\":NaN}", "[,]"))
            assertNull("should refuse: $bad", JsonFormat.format(bad))
    }

    @Test fun minifyRemovesWhitespaceOutsideStringsAndPreservesScalarTokens() {
        assertEquals("{\"a\":[1,2],\"s\":\"a b\",\"n\":1.50}", JsonFormat.minify(" { \"a\" : [ 1, 2 ], \"s\" : \"a b\", \"n\" : 1.50 } "))
        assertEquals("[]", JsonFormat.minify("[ ]"))
    }

    @Test fun minifyRefusesTheSameInvalidJsonAsFormat() {
        for (bad in listOf("", "{", "{\"a\":1,}", "[1 2]", "{\"a\":NaN}", "{} trailing"))
            assertNull("minify should refuse: $bad", JsonFormat.minify(bad))
    }

}
