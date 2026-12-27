package dev.akash.skyplayer

import dev.akash.skyplayer.pigeon.FlutterError
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class FaultsTest {
    @Test
    fun `an exception goes to Dart without its words`() {
        val cause = IllegalArgumentException("Cookie: session=secret")
        val error = assertThrows(FlutterError::class.java) {
            withoutWords { throw IllegalStateException("https://host.test/film?token=secret", cause) }
        }
        val told = listOf(error.code, error.message, error.details).joinToString("\n")
        assertFalse(told, told.contains("secret") || told.contains("host.test"))
        // What is left says what broke, and where.
        assertTrue(told, told.contains("java.lang.IllegalStateException"))
        assertTrue(told, told.contains("FaultsTest"))
    }

    @Test
    fun `an error in our own words stays as it is`() {
        val ours = FlutterError("no-player", "There is no player 3")
        assertSame(ours, assertThrows(FlutterError::class.java) { withoutWords { throw ours } })
    }

    @Test
    fun `an answer passes through`() = assertEquals(3, withoutWords { 3 })
}
