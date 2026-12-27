package dev.akash.device_levels

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The arithmetic behind the player's volume and brightness swipes on Android. */
internal class DeviceLevelsTest {
    @Test
    fun indexFor_roundsToTheNearestStepOfTheStream() {
        assertEquals(8, DeviceLevels.indexFor(0.5, 15))
        assertEquals(0, DeviceLevels.indexFor(-1.0, 15))
        assertEquals(15, DeviceLevels.indexFor(2.0, 15))
        assertEquals(0, DeviceLevels.indexFor(Double.NaN, 15))
        assertEquals(0, DeviceLevels.indexFor(0.5, 0))
    }

    @Test
    fun levelFor_isTheShareOfTheStream() {
        assertEquals(8.0 / 15, DeviceLevels.levelFor(8, 15))
        assertEquals(1.0, DeviceLevels.levelFor(20, 15))
        assertEquals(0.0, DeviceLevels.levelFor(3, 0))
    }

    @Test
    fun heldBack_isOnlyARaiseThatDidNotTake() {
        // The hearing-safety limit: a raise past the safe level stays where it was until the person confirms.
        assertTrue(DeviceLevels.heldBack(wanted = 12, before = 10, actual = 10))
        assertFalse(DeviceLevels.heldBack(wanted = 12, before = 10, actual = 12))
        // A lowering is never held back.
        assertFalse(DeviceLevels.heldBack(wanted = 4, before = 10, actual = 10))
    }

    @Test
    fun windowBrightness_neverGoesUnderTheFloor() {
        // 0 turns some panels' backlight off: VLC's floor.
        assertEquals(0.01f, DeviceLevels.windowBrightness(0.0))
        assertEquals(0.01f, DeviceLevels.windowBrightness(Double.NaN))
        assertEquals(0.5f, DeviceLevels.windowBrightness(0.5))
        assertEquals(1f, DeviceLevels.windowBrightness(1.5))
    }

    @Test
    fun systemBrightness_isTheSettingOverItsMaximum() {
        assertEquals(128.0 / 255, DeviceLevels.systemBrightness(128, 255))
        assertEquals(1.0, DeviceLevels.systemBrightness(300, 255))
        assertEquals(0.5, DeviceLevels.systemBrightness(2048, 4096))
        // A maximum the platform didn't give: the usual 255.
        assertEquals(100.0 / 255, DeviceLevels.systemBrightness(100, 0))
    }
}
