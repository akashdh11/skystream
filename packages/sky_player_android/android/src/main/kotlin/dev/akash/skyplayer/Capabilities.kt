package dev.akash.skyplayer

import dev.akash.skyplayer.pigeon.CapabilitiesMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.HeaderSupportMessage
import dev.akash.skyplayer.pigeon.SubtitleStyleFieldMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage
import dev.akash.skyplayer.pigeon.VideoSelectionMessage

/** Parts of the engine that were or are off until they have proved themselves on a device. */
internal data class Gates(
    val seekPreviews: Boolean = true,
    val preload: Boolean = true,
    val assStyleOverride: Boolean = false,
)

/**
 * What the engine can do on this device. The Dart constant `kAndroidInitialCapabilities` is the
 * same table without what depends on the device or the app.
 */
internal fun capabilitiesOf(isTv: Boolean, gates: Gates, hasInterceptorHook: Boolean) =
    CapabilitiesMessage(
        name = ENGINE_NAME,
        // delivery
        hls = true,
        dash = true,
        dashLive = true,
        dashMultiPeriod = true,
        clearKey = true,
        clearKeyMultiKey = true,
        widevine = true,
        headers = HeaderSupportMessage.ALL,
        videoInterceptor = hasInterceptorHook,
        dnsOverHttps = true,
        serverCookies = true,
        authorizationStays = true,
        // buffering and transport
        byteBudget = true,
        backBuffer = true,
        diskCache = true,
        adaptiveBitrate = true,
        videoSelection = VideoSelectionMessage.PIN,
        // A TV box has one decoder, little memory to spare beside the film, and no disk cache.
        preload = gates.preload && !isTv,
        keepsPicture = true,
        seekPreviews = gates.seekPreviews && !isTv,
        scrubbing = true,
        frameStep = false,
        liveEdgeSeek = true,
        dvrWindow = true,
        minRate = 0.25,
        maxRate = 4.0,
        // sound
        maxVolume = 2.0,
        audioDelay = false,
        audioPassthrough = true,
        audioCompressor = true,
        // picture
        decoderModes = DECODER_MODES,
        tunneling = true,
        frameRateMatching = true,
        toneMapping = false,
        deinterlace = false,
        hdrOutput = true,
        videoFits = listOf(VideoFitMessage.FIT, VideoFitMessage.CROP, VideoFitMessage.STRETCH),
        videoTransform = true,
        // subtitles
        rendersTextSubtitles = true,
        externalSubtitles = true,
        externalSubtitlesWithoutReload = true,
        subtitleStyleFields = STYLE_FIELDS,
        assStyleOverride = gates.assStyleOverride,
        subtitleDelay = true,
        embeddedSubtitleDelay = true,
        subtitleEncoding = true,
        secondarySubtitles = false,
        // platform
        pip = false,
        backgroundAudio = true,
        mediaSession = true,
        stats = true,
    )

// By name, so that a new one in the bridge isn't promised before it is built.
private val DECODER_MODES = listOf(
    DecoderModeMessage.AUTO,
    DecoderModeMessage.HW_PLUS_SW,
    DecoderModeMessage.SW_PLUS_HW,
    DecoderModeMessage.HW_ONLY,
    DecoderModeMessage.HW_PREFER_SW_AUDIO,
    DecoderModeMessage.HW_PREFER_HW_AUDIO,
)
private val STYLE_FIELDS = listOf(
    SubtitleStyleFieldMessage.FONT_FAMILY,
    SubtitleStyleFieldMessage.FONT_SCALE,
    SubtitleStyleFieldMessage.BOLD,
    SubtitleStyleFieldMessage.ITALIC,
    SubtitleStyleFieldMessage.TEXT_COLOR,
    SubtitleStyleFieldMessage.EDGE,
    SubtitleStyleFieldMessage.EDGE_COLOR,
    SubtitleStyleFieldMessage.EDGE_SIZE,
    SubtitleStyleFieldMessage.BACKGROUND,
    SubtitleStyleFieldMessage.BACKGROUND_RADIUS,
    SubtitleStyleFieldMessage.WINDOW,
    SubtitleStyleFieldMessage.ALIGNMENT,
    SubtitleStyleFieldMessage.BOTTOM_OFFSET,
)

/** The engine in logs, and the path inside it that plays: it has only one. */
internal const val ENGINE_NAME = "media3"
