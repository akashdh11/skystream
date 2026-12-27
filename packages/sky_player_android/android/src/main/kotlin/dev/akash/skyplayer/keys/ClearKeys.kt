package dev.akash.skyplayer.keys

import java.nio.ByteBuffer
import java.util.UUID
import kotlin.io.encoding.Base64

/** What a key is, and the ID of one: sixteen bytes. */
private val SIXTEEN_BYTES = Regex("[0-9a-f]{32}")

/** The ID that a stream has where it names none. */
private const val NO_ID = "00000000000000000000000000000000"

/**
 * The ClearKey keys of a source, each under its ID, all in lower case hex. Neither its text nor an
 * error of it says one.
 */
internal class ClearKeys private constructor(private val keys: Map<String, String>) {
    /** Which keys these are. */
    val ids: List<UUID> = keys.keys.map { id ->
        val bytes = ByteBuffer.wrap(id.hexToByteArray())
        UUID(bytes.getLong(), bytes.getLong())
    }

    /**
     * What a licence server would answer: a set of JSON Web Keys (W3C, Encrypted Media Extensions 9.1.4).
     *
     * A single key also stands under the ID of zeros: a stream with that names none, and can only mean
     * this one. With several nobody knows which.
     */
    fun licence(): ByteArray {
        val single = keys.values.singleOrNull()
        val all = if (single == null) keys else mapOf(NO_ID to single) + keys
        return all.entries.joinToString(",", """{"keys":[""", """],"type":"temporary"}""") { (id, key) ->
            """{"kty":"oct","kid":"${id.toBase64()}","k":"${key.toBase64()}"}"""
        }.encodeToByteArray()
    }

    override fun toString() = "${keys.size} keys"

    companion object {
        /**
         * Those of [given] that are keys, or null when none is. They come from an extension: upper case, and
         * the dashes of a UUID, don't matter. What is no key is left out, and doesn't spoil the others. Where
         * two writings of one ID have different keys, the later one counts, as with headers.
         */
        fun of(given: Map<String, String>): ClearKeys? {
            val keys = LinkedHashMap<String, String>()
            for ((id, key) in given) keys[hexOf(id) ?: continue] = hexOf(key) ?: continue
            return if (keys.isEmpty()) null else ClearKeys(keys)
        }

        private fun hexOf(text: String) = text.trim().replace("-", "").lowercase().takeIf(SIXTEEN_BYTES::matches)
    }
}

/** As a JSON Web Key has it: the alphabet for addresses, and nothing to fill it up. */
private val BASE64 = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT)

private fun String.toBase64() = BASE64.encode(hexToByteArray())
