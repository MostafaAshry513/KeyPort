package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

class OrphanTextTest {
    @Test fun textTypedWithNoTabIsAdoptedNotCleared() {
        assertEquals(OrphanText.Act.ADOPT, OrphanText.decide(false, "alpha\nbeta\nalpha"))
    }
    @Test fun anEmptyDoclessEditorIsStillCleared() {
        assertEquals(OrphanText.Act.CLEAR, OrphanText.decide(false, ""))
    }
    @Test fun anEditorWithATabIsLeftAlone() {
        assertEquals(OrphanText.Act.NONE, OrphanText.decide(true, "x"))
    }
}
