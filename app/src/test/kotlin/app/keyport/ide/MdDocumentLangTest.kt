package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The language an exported page declares.
 *
 * The cases are about the two mistakes that would matter: an English document flipped by one Arabic word, and an Arabic
 * document pushed back to English by a page of code examples inside it.
 */
class MdDocumentLangTest {

    @Test fun anEnglishDocumentStaysEnglish() {
        val l = MdDocumentLang.of("# Title\n\nA paragraph in English with a single عربي word in it.\n")
        assertEquals("en", l.code)
        assertFalse(l.rtl)
    }

    @Test fun anArabicDocumentIsArabicAndRightToLeft() {
        val l = MdDocumentLang.of("# عنوان\n\nهذه فقرة مكتوبة بالعربية بالكامل، وليس فيها كلمة إنجليزية.\n")
        assertEquals("ar", l.code)
        assertTrue(l.rtl)
    }

    @Test fun codeDoesNotVote() {
        // An Arabic document with a page of Kotlin in it must stay Arabic: the code is Latin by nature and counting it
        // would let the examples decide the page's direction.
        val src = buildString {
            append("فقرة عربية قصيرة هنا.\n\n```kotlin\n")
            for (i in 1..40) append("val identifier$i = someFunction(argument$i) // a long English comment line\n")
            append("```\n\nوهذه فقرة عربية أخرى فيها `inlineCode` فقط.\n")
        }
        val l = MdDocumentLang.of(src)
        assertEquals("ar", l.code)
    }

    @Test fun inlineCodeDoesNotVote() {
        val l = MdDocumentLang.of("عربي `EnglishIdentifierName` عربي\n")
        assertEquals("ar", l.code)
    }

    @Test fun anEmptyDocumentIsEnglish() {
        assertEquals("en", MdDocumentLang.of("").code)
    }

    @Test fun aTieGoesToEnglish() {
        // "abc" and "أبج" are three letters each. A wrong lang is a smaller harm than a wrong direction.
        val l = MdDocumentLang.of("abc أبج\n")
        assertEquals("en", l.code)
        assertFalse(l.rtl)
    }

    @Test fun theExportDeclaresWhatItDetected() {
        val ar = MdHtml.document("# عنوان\n\nفقرة عربية بالكامل هنا.\n").html
        assertTrue(ar.contains("<html lang=\"ar\" dir=\"rtl\">"))
        val en = MdHtml.document("# Title\n\nAn English paragraph.\n").html
        assertTrue(en.contains("<html lang=\"en\">"))
        assertFalse(en.contains("dir=\"rtl\""))
    }
    @Test fun codeInsideAnArabicDocumentIsPinnedLeftToRight() {
        // The rule the direction must not cross: an RTL page reorders and mirrors its code unless the code says otherwise.
        val html = MdHtml.document("# عنوان\n\nفقرة عربية فيها `identifier_name` ثم كود:\n\n```kotlin\nval x = f(a, b)\n```\n").html
        assertTrue(html.contains("dir=\"rtl\""))
        assertTrue("inline code must not be reordered", html.contains("<code dir=\"ltr\">identifier_name</code>"))
        assertTrue("a code block must not be reordered", html.contains("<pre dir=\"ltr\">"))
    }

}
