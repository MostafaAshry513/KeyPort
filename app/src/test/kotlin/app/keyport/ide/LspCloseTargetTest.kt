package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** Which client a closing tab's close call goes to, and the case that used to go to the wrong one. */
class LspCloseTargetTest {
    @Test fun aLocalTabClosesTheDeviceClient() {
        assertEquals(LspCloseTarget.Pick.LOCAL, LspCloseTarget.pick(isRemote = false, hasKey = false))
        assertEquals(LspCloseTarget.Pick.LOCAL, LspCloseTarget.pick(isRemote = false, hasKey = true))
    }

    @Test fun aRemoteTabWithAKeyClosesTheServerClient() {
        assertEquals(LspCloseTarget.Pick.REMOTE, LspCloseTarget.pick(isRemote = true, hasKey = true))
    }

    /** THE DEFECT: a remote tab with no key used to fall through to the device's client. */
    @Test fun aRemoteTabWithNoKeyTellsNobody() {
        assertEquals(LspCloseTarget.Pick.NONE, LspCloseTarget.pick(isRemote = true, hasKey = false))
    }
}
