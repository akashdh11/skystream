package dev.akash.skyplayer

import dev.akash.skyplayer.pigeon.CapabilitiesMessage
import dev.akash.skyplayer.pigeon.HeaderSupportMessage
import dev.akash.skyplayer.pigeon.VideoSelectionMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CapabilitiesTest {
    private val everyGate = Gates(seekPreviews = true, preload = true, assStyleOverride = true)
    private val noGate = Gates(seekPreviews = false, preload = false, assStyleOverride = false)

    private fun capabilities(
        isTv: Boolean = false,
        gates: Gates = Gates(),
        hasInterceptorHook: Boolean = false,
    ) = capabilitiesOf(isTv, gates, hasInterceptorHook)

    /** The names of the flags that are true. */
    private fun CapabilitiesMessage.yes(): Set<String> =
        CapabilitiesMessage::class.java.declaredFields
            .filter { it.type == Boolean::class.javaPrimitiveType }
            .onEach { it.isAccessible = true }
            .filter { it.getBoolean(this) }
            .map { it.name }
            .toSet()

    @Test
    fun `a phone can do all of this`() {
        val c = capabilities()
        assertEquals(
            setOf(
                "hls", "dash", "dashLive", "dashMultiPeriod", "clearKey", "clearKeyMultiKey", "widevine",
                "dnsOverHttps", "serverCookies", "authorizationStays",
                "byteBudget", "backBuffer", "diskCache", "adaptiveBitrate", "scrubbing",
                "liveEdgeSeek", "dvrWindow", "audioPassthrough", "audioCompressor", "tunneling",
                "frameRateMatching", "hdrOutput", "videoTransform", "rendersTextSubtitles",
                "externalSubtitles", "externalSubtitlesWithoutReload", "subtitleDelay",
                "embeddedSubtitleDelay", "subtitleEncoding", "backgroundAudio", "mediaSession", "stats", "preload",
                "seekPreviews", "keepsPicture",
            ),
            c.yes(),
        )
        assertEquals("media3", c.name)
        assertEquals(HeaderSupportMessage.ALL, c.headers)
        assertEquals(VideoSelectionMessage.PIN, c.videoSelection)
        assertEquals(listOf(0.25, 4.0, 2.0), listOf(c.minRate, c.maxRate, c.maxVolume))
        assertEquals(
            listOf("AUTO", "HW_PLUS_SW", "SW_PLUS_HW", "HW_ONLY", "HW_PREFER_SW_AUDIO", "HW_PREFER_HW_AUDIO"),
            c.decoderModes.map { it.name },
        )
        // Not `original`, the picture in its own size.
        assertEquals(listOf("FIT", "CROP", "STRETCH"), c.videoFits.map { it.name })
        assertEquals(
            listOf(
                "FONT_FAMILY", "FONT_SCALE", "BOLD", "ITALIC", "TEXT_COLOR", "EDGE", "EDGE_COLOR", "EDGE_SIZE",
                "BACKGROUND", "BACKGROUND_RADIUS", "WINDOW", "ALIGNMENT", "BOTTOM_OFFSET",
            ),
            c.subtitleStyleFields.map { it.name },
        )
    }

    @Test
    fun `a TV has no pictures on the seek bar, and gets no next film ready`() {
        val phone = capabilities(gates = everyGate)
        val tv = capabilities(isTv = true, gates = everyGate)
        assertTrue(phone.seekPreviews && phone.preload)
        assertEquals(phone.copy(seekPreviews = false, preload = false), tv)
    }

    @Test
    fun `each gate opens its own flag and no other`() {
        val closed = capabilities(gates = noGate)
        assertEquals(closed.copy(seekPreviews = true), capabilities(gates = noGate.copy(seekPreviews = true)))
        assertEquals(closed.copy(preload = true), capabilities(gates = noGate.copy(preload = true)))
        assertEquals(closed.copy(assStyleOverride = true), capabilities(gates = noGate.copy(assStyleOverride = true)))
    }

    @Test
    fun `an extension's interceptor runs only where the app has set the hook`() {
        assertFalse(capabilities().videoInterceptor)
        assertEquals(capabilities().copy(videoInterceptor = true), capabilities(hasInterceptorHook = true))
    }
}
