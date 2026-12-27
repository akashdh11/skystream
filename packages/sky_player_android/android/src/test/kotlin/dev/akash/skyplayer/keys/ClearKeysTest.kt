package dev.akash.skyplayer.keys

import java.util.Base64
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/** All made up: sixteen times one byte. The last ones have the letters that differ between the two Base64s. */
internal const val ID_1 = "11111111111111111111111111111111"
internal const val ID_2 = "22222222222222222222222222222222"
internal const val KEY_1 = "fbfffbfffbfffbfffbfffbfffbfffbff"
internal const val KEY_2 = "ffeffeffeffeffeffeffeffeffeffeff"
internal const val ZEROS = "00000000000000000000000000000000"

internal class ClearKeysTest {
    private fun base64(hex: String) = Base64.getUrlEncoder().withoutPadding()
        .encodeToString(hex.chunked(2).map { it.toInt(16).toByte() }.toByteArray())

    private fun webKey(id: String, key: String) =
        """{"kty":"oct","kid":"${base64(id)}","k":"${base64(key)}"}"""

    private fun licenceOf(vararg keys: Pair<String, String>) = ClearKeys.of(mapOf(*keys))?.licence()?.decodeToString()

    private fun answer(vararg keys: String) = """{"keys":[${keys.joinToString(",")}],"type":"temporary"}"""

    @Test
    fun `all keys are in one answer`() {
        assertEquals(
            answer(webKey(ID_1, KEY_1), webKey(ID_2, KEY_2)),
            licenceOf(ID_1 to KEY_1, ID_2 to KEY_2),
        )
    }

    @Test
    fun `a single key also stands for a stream that names none`() {
        assertEquals(answer(webKey(ZEROS, KEY_1), webKey(ID_1, KEY_1)), licenceOf(ID_1 to KEY_1))
        assertEquals(answer(webKey(ZEROS, KEY_1)), licenceOf(ZEROS to KEY_1))
    }

    @Test
    fun `upper case, dashes and blanks don't matter`() {
        val id = "AABBCCDD-eeff-0011-2233-445566778899"
        assertEquals(
            licenceOf("aabbccddeeff00112233445566778899" to KEY_1),
            licenceOf(" $id\n" to " ${KEY_1.uppercase()} "),
        )
        assertEquals(listOf(UUID.fromString(id)), ClearKeys.of(mapOf(id to KEY_1))!!.ids)
    }

    /** Too short, too long, no hex, empty, a JSON string's end, and digits that are no ASCII. */
    private val nonsense = listOf(
        "1111", "$ID_1 11", "1".repeat(33), "z".repeat(32), "", "\"}]".padEnd(32, '1'), "\u0661".repeat(32), "-", "\u0000",
    )

    @Test
    fun `what is no key doesn't spoil the others`() {
        val right = answer(webKey(ID_1, KEY_1), webKey(ID_2, KEY_2))
        for (none in nonsense) {
            assertEquals(right, licenceOf(none to KEY_1, ID_1 to KEY_1, ID_2 to KEY_2))
            assertEquals(right, licenceOf(ID_1 to KEY_1, ID_2 to KEY_2, "3".repeat(32) to none))
        }
    }

    @Test
    fun `where nothing is a key there are none`() {
        assertNull(licenceOf())
        for (none in nonsense) {
            assertNull(licenceOf(none to KEY_1))
            assertNull(licenceOf(ID_1 to none))
        }
    }

    @Test
    fun `an ID that comes twice has one key, the later one`() {
        val id = "aabbccddeeff00112233445566778899"
        assertEquals(licenceOf(id to KEY_2), licenceOf(id to KEY_1, id.uppercase() to KEY_2))
    }

    @Test
    fun `its text says no key`() {
        val text = ClearKeys.of(mapOf(ID_1 to KEY_1)).toString()
        assertFalse(text.contains(ID_1) || text.contains(KEY_1))
        assertEquals("1 keys", text)
    }
}
