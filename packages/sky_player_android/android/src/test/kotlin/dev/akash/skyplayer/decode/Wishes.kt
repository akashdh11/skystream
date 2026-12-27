package dev.akash.skyplayer.decode

import dev.akash.skyplayer.pigeon.CompressorMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.DeinterlaceModeMessage
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.PassthroughModeMessage
import dev.akash.skyplayer.pigeon.ToneMappingMessage

/** The compressor as the app sets it when the viewer turns it on: CloudStream's own values. */
internal val COMPRESSOR = CompressorMessage(
    thresholdDb = -24.0,
    ratio = 8.0,
    attackMs = 5.0,
    releaseMs = 400.0,
    makeupDb = 12.0,
)

/** What Dart configures, from what these tests are about. */
internal fun optionsWith(
    mode: DecoderModeMessage = DecoderModeMessage.AUTO,
    passthrough: PassthroughModeMessage = PassthroughModeMessage.AUTO,
    tunneling: Boolean = false,
    compressor: CompressorMessage? = null,
    frameRate: FrameRateMatchingMessage = FrameRateMatchingMessage.OFF,
) = OptionsMessage(
    decoderMode = mode,
    passthrough = passthrough,
    tunneling = tunneling,
    frameRateMatching = frameRate,
    toneMapping = ToneMappingMessage.AUTO,
    deinterlace = DeinterlaceModeMessage.AUTO,
    seekPreviews = false,
    dohAddresses = emptyList(),
    compressor = compressor,
)

/** The plan of a new open, from what these tests are about. */
internal fun planFor(
    mode: DecoderModeMessage = DecoderModeMessage.AUTO,
    isTv: Boolean = false,
    passthrough: PassthroughModeMessage = PassthroughModeMessage.AUTO,
    tunneling: Boolean = false,
    compressor: CompressorMessage? = null,
) = decoderPlanOf(optionsWith(mode, passthrough, tunneling, compressor), isTv)
