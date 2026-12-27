package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Which test the caret is in, and the node id pytest will collect for it.
 *
 * The cases here are the ones that make the wrong answer look right: a second test below the first, a helper below a
 * test, a class pytest does not collect, and a class inside a class.
 */
class PyTestTargetTest {

    private fun find(src: String, line: Int) = PyTestTarget.find(src, line)

    @Test fun aModuleLevelTestIsItsOwnName() {
        val src = "import pytest\n\n\ndef test_alpha():\n    assert True\n"
        val r = find(src, 4)
        assertEquals("test_alpha", r.target?.nodeId)
        assertNull(r.target?.cls)
    }

    @Test fun aTestInACollectedClassCarriesTheClassName() {
        val src = "class TestThing:\n    def test_beta(self):\n        assert True\n"
        val r = find(src, 2)
        assertEquals("TestThing::test_beta", r.target?.nodeId)
        assertEquals("TestThing", r.target?.cls)
    }

    @Test fun theCaretInASecondTestDoesNotGetTheFirst() {
        val src = "def test_one():\n    pass\n\n\ndef test_two():\n    x = 1\n    assert x\n"
        assertEquals("test_two", find(src, 6).target?.nodeId)
        assertEquals("test_one", find(src, 1).target?.nodeId)
    }

    @Test fun aHelperBelowATestIsNotTheTest() {
        // the first def above the caret is the helper; the answer is that the caret is not in a test at all
        val src = "def test_one():\n    pass\n\n\ndef helper():\n    return 1\n"
        val r = find(src, 5)
        assertNull(r.target)
        assertTrue(r.reason.contains("not a test"))
    }

    @Test fun anAsyncTestIsATest() {
        val src = "async def test_async():\n    assert True\n"
        assertEquals("test_async", find(src, 1).target?.nodeId)
    }

    @Test fun aClassPytestDoesNotCollectIsRefusedRatherThanNamed() {
        val src = "class Helper:\n    def test_x(self):\n        pass\n"
        val r = find(src, 2)
        assertNull(r.target)
        assertTrue(r.reason.contains("Helper"))
        assertTrue(r.reason.contains("does not collect"))
    }

    @Test fun aClassInsideAClassIsRefused() {
        val src = "class TestOuter:\n    class Inner:\n        def test_deep(self):\n            pass\n"
        val r = find(src, 3)
        assertNull(r.target)
        assertTrue(r.reason.contains("nested"))
    }

    @Test fun aParametrisedTestGetsTheIdWithoutAParameterSuffix() {
        val src = "import pytest\n\n\n@pytest.mark.parametrize(\"n\", [1, 2])\ndef test_p(n):\n    assert n\n"
        assertEquals("test_p", find(src, 5).target?.nodeId)
    }

    @Test fun aDecoratedMethodInAClassKeepsItsClassName() {
        val src = "class TestK:\n    @pytest.mark.skip\n    def test_skipped(self):\n        pass\n"
        assertEquals("TestK::test_skipped", find(src, 3).target?.nodeId)
    }

    @Test fun theCaretOnTheDefLineItselfIsThatTest() {
        val src = "def test_here():\n    pass\n"
        assertEquals("test_here", find(src, 0).target?.nodeId)
    }

    @Test fun aCaretOutsideAnyFunctionSaysSo() {
        val src = "import os\n\nX = 1\n"
        val r = find(src, 2)
        assertNull(r.target)
        assertTrue(r.reason.contains("not inside a function"))
    }

    @Test fun anIndentedDefIsFoundThroughItsOwnIndentation() {
        // the def is inside an if, so nothing at module level encloses the caret; the walk still finds it and names it
        val src = "if True:\n    def test_guarded():\n        pass\n"
        assertEquals("test_guarded", find(src, 2).target?.nodeId)
    }

    @Test fun findClassNamesTheCollectedClassAroundTheCaret() {
        val src = "class TestThing:\n    def test_beta(self):\n        assert True\n"
        assertEquals("TestThing", PyTestTarget.findClass(src, 2).target?.nodeId)
        assertEquals("TestThing", PyTestTarget.findClass(src, 0).target?.nodeId)
    }

    @Test fun findClassAcceptsASiblingTopLevelTestClassAfterAnotherClass() {
        val src = "class TestFirst:\n    pass\n\nclass TestSecond:\n    def test_ok(self):\n        pass\n"
        val r = PyTestTarget.findClass(src, 4)
        assertEquals("TestSecond", r.target?.nodeId)
        assertEquals("TestSecond", r.target?.cls)
    }

    @Test fun findClassRefusesUncollectedAndNestedTestClassesAndNoClass() {
        val helper = "class Helper:\n    def test_x(self):\n        pass\n"
        val h = PyTestTarget.findClass(helper, 2)
        assertNull(h.target)
        assertTrue(h.reason.contains("Helper") && h.reason.contains("does not collect"))
        val nested = "class TestOuter:\n    class TestInner:\n        def test_deep(self):\n            pass\n"
        val n = PyTestTarget.findClass(nested, 3)
        assertNull(n.target)
        assertTrue(n.reason.contains("nested"))
        val none = PyTestTarget.findClass("import os\nX = 1\n", 1)
        assertNull(none.target)
        assertTrue(none.reason.contains("not inside a class"))
    }

}
