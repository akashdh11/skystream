package dev.akash.skystream

import org.junit.Assert.assertEquals
import org.junit.Test

class FullyDrawnOnceTest {
    @Test fun reportsOnTheFirstCall() {
        var reports = 0
        val once = FullyDrawnOnce { reports++ }
        assertEquals(0, reports)
        once.onFlutterUiDisplayed()
        assertEquals(1, reports)
    }

    @Test fun reportsOnceAndNeverAgain() {
        var reports = 0
        val once = FullyDrawnOnce { reports++ }
        repeat(3) { once.onFlutterUiDisplayed() }
        assertEquals(1, reports)
    }
}
