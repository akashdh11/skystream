package dev.akash.skyplayer.net

import android.content.Context
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultDataSource

/** How the engine gets to a source. */
internal enum class Transport {
    /** Over `http` and `https`, or to a file on the device. */
    WEB,

    /** A transport stream that somebody sends to this device, or to a group of devices. */
    UDP,

    /** A session with a media server. */
    RTSP,
}

/**
 * Which way leads to this source, by the scheme of the link that the app itself hands over. That link is the only
 * one that may lead out of the web. Whatever the web names (a redirect, a playlist, a segment, a key, a subtitle)
 * ends at [isWebAddress], or at [OnDevice]: a page on the web must not have this device listen on a port, or talk to a
 * camera in the viewer's home. So nobody may ask this of any other address.
 */
internal val SkySource.transport: Transport
    get() = when {
        isLocal -> Transport.WEB
        else -> when (uri.trimStart().substringBefore(':').lowercase()) {
            "udp" -> Transport.UDP
            "rtsp" -> Transport.RTSP
            else -> Transport.WEB
        }
    }

/** The schemes of what lies on the device. A path has none. */
private val ON_DEVICE = setOf(null, "", "file", "content", "asset", "android.resource", "rawresource", "data")

/**
 * Media3's way to what lies on the device, and from there to the web. Left alone it takes `udp:` and `rtmp:` too,
 * whoever names them: a subtitle's address, or a playlist that was saved on the device.
 */
internal class OnDevice(private val media3: DataSource) : DataSource by media3 {
    constructor(context: Context, web: DataSource) : this(DefaultDataSource(context, web))

    override fun open(dataSpec: DataSpec): Long {
        val address = dataSpec.uri
        if (address.scheme?.lowercase() !in ON_DEVICE && !isWebAddress(address.toString())) throw UnsupportedAddress()
        return media3.open(dataSpec)
    }

    /** Kotlin passes on only what an interface leaves open, and this has a body there. */
    override fun getResponseHeaders(): Map<String, List<String>> = media3.responseHeaders
}
