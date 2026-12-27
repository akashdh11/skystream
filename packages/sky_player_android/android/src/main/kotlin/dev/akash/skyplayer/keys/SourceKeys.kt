package dev.akash.skyplayer.keys

import android.os.Looper
import android.util.Pair
import androidx.media3.common.C
import androidx.media3.common.DrmInitData
import androidx.media3.common.DrmInitData.SchemeData
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.dash.manifest.DashManifestParser
import androidx.media3.exoplayer.drm.DefaultDrmSessionManager
import androidx.media3.exoplayer.drm.DrmSessionEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.drm.DrmSessionManagerProvider
import androidx.media3.exoplayer.drm.ExoMediaDrm
import androidx.media3.exoplayer.drm.ExoMediaDrm.KeyRequest
import androidx.media3.exoplayer.drm.ExoMediaDrm.ProvisionRequest
import androidx.media3.exoplayer.drm.HttpMediaDrmCallback
import androidx.media3.exoplayer.drm.LocalMediaDrmCallback
import androidx.media3.exoplayer.drm.MediaDrmCallback
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.LoadErrorInfo
import androidx.media3.extractor.mp4.PsshAtomUtil
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.net.DrmKind
import dev.akash.skyplayer.net.SkySource
import java.util.UUID
import org.xmlpull.v1.XmlPullParser

/**
 * How the encrypted parts of a [source] are decrypted. Android does it, and so the picture stays in the
 * decoder: [drm] is the way to its `MediaDrm`. [licences] is the way to a licence server.
 */
internal class SourceKeys(
    private val source: SkySource,
    private val licences: DataSource.Factory,
    private val drm: ExoMediaDrm.Provider,
) {
    private val keys = ClearKeys.of(source.clearKeys)

    /**
     * For one media source. Null where the source brings nothing to decrypt with, or only keys that are
     * none: no `MediaDrm` is opened then. Media3 leaves out encrypted tracks, and the player says `drm` when
     * no picture or no sound is left.
     *
     * Each media source needs a new one, which belongs to the playback thread of its ExoPlayer. The one
     * before has closed its sessions by then, with its ExoPlayer: a weak device has few of them.
     */
    fun sessions(): DrmSessionManagerProvider? {
        val address = source.licenceUri?.takeIf { it.isNotBlank() }
        val manager = when {
            keys != null -> SameKeys(over(C.CLEARKEY_UUID, LocalMediaDrmCallback(keys.licence()), several = false), keys.ids)
            source.clearKeys.isNotEmpty() -> return null
            source.drm == DrmKind.WIDEVINE -> over(C.WIDEVINE_UUID, licenceServer(address), several = true)
            source.drm == DrmKind.CLEAR_KEY && address != null ->
                over(C.CLEARKEY_UUID, licenceServer(address), several = true)
            else -> return null
        }
        return DrmSessionManagerProvider { manager }
    }

    /**
     * Reads a DASH manifest. Media3 takes a track for a clear one where the manifest says that it is
     * encrypted and names no key ID, or one of zeros, and it ends at an ID without dashes. With the source's
     * own keys nobody needs that ID.
     */
    fun manifests(): DashManifestParser = if (source.clearKeys.isEmpty()) DashManifestParser() else AnyKeyId()

    /** One of [several] sessions has the keys of what it was opened for, and a single one has all there are. */
    private fun over(scheme: UUID, callback: MediaDrmCallback, several: Boolean): DrmSessionManager =
        DefaultDrmSessionManager.Builder()
            .setUuidAndExoMediaDrmProvider(scheme, drm)
            .setMultiSession(several)
            // Many a channel begins, or has its advertisements, in the clear.
            .setPlayClearSamplesWithoutKeys(true)
            .setLoadErrorHandlingPolicy(LicenceTries())
            .build(callback)

    private fun licenceServer(address: String?): MediaDrmCallback {
        // The manifest may name a server as well. The source's address is the one that its headers are for.
        val server = HttpMediaDrmCallback(address, /* forceDefaultLicenseUrl = */ address != null, licences)
        // Media3 sets one itself, over all that come with the request.
        source.licenceHeaders.others.entries.firstOrNull { it.key.equals(CONTENT_TYPE, ignoreCase = true) }
            ?.let { server.setKeyRequestProperty(CONTENT_TYPE, it.value) }
        return LicenceServer(server)
    }

    private companion object {
        const val CONTENT_TYPE = "Content-Type"
    }
}

/**
 * A device that has never played Widevine asks its maker's server for a certificate first. The source's
 * headers, which may hold a login, are none of that server's business.
 */
private class LicenceServer(private val server: HttpMediaDrmCallback) : MediaDrmCallback {
    private val maker = HttpMediaDrmCallback(/* defaultLicenseUrl = */ null, DefaultHttpDataSource.Factory())

    override fun executeProvisionRequest(uuid: UUID, request: ProvisionRequest) =
        maker.executeProvisionRequest(uuid, request)

    override fun executeKeyRequest(uuid: UUID, request: KeyRequest) = server.executeKeyRequest(uuid, request)
}

/**
 * One more try where the connection broke, as for everything before the first picture. A server that
 * says no means it. Licences are asked for on threads of their own, which `LoadRules` isn't made for.
 */
private class LicenceTries : DefaultLoadErrorHandlingPolicy(/* minimumLoadableRetryCount = */ 1) {
    override fun getRetryDelayMsFor(info: LoadErrorInfo) =
        if (faultOf(info.exception) == LoadFault.CONNECTION) AGAIN_MS else C.TIME_UNSET

    private companion object {
        const val AGAIN_MS = 1_000L
    }
}

/**
 * Opens [manager]'s session for the keys with these [ids], whatever an encrypted track says that it needs.
 * It has all keys that there are, and Android finds the right one by the ID that each sample has.
 *
 * A stream may name another scheme only (Widevine, PlayReady), and Media3 wouldn't look for a ClearKey
 * there. Or it has a box of its own that Android's ClearKey can't read.
 */
private class SameKeys(private val manager: DrmSessionManager, ids: List<UUID>) : DrmSessionManager {
    private val ours = SchemeData(
        C.CLEARKEY_UUID,
        MimeTypes.VIDEO_MP4,
        PsshAtomUtil.buildPsshAtom(C.COMMON_PSSH_UUID, ids.toTypedArray(), /* data = */ null),
    )

    private fun Format.withOurs(): Format {
        val theirs = drmInitData ?: return this
        return buildUpon().setDrmInitData(DrmInitData(theirs.schemeType, ours)).build()
    }

    override fun prepare() = manager.prepare()

    override fun release() = manager.release()

    override fun setPlayer(playbackLooper: Looper, playerId: PlayerId) = manager.setPlayer(playbackLooper, playerId)

    override fun preacquireSession(events: DrmSessionEventListener.EventDispatcher?, format: Format) =
        manager.preacquireSession(events, format.withOurs())

    override fun acquireSession(events: DrmSessionEventListener.EventDispatcher?, format: Format) =
        manager.acquireSession(events, format.withOurs())

    override fun getCryptoType(format: Format) = manager.getCryptoType(format.withOurs())
}

/** Marks what a manifest says is encrypted, and reads nothing else about it. */
private class AnyKeyId : DashManifestParser() {
    override fun parseContentProtection(xpp: XmlPullParser): Pair<String?, SchemeData?> {
        val isCommon = xpp.getAttributeValue(null, "schemeIdUri").equals(COMMON, ignoreCase = true)
        val type = if (isCommon) xpp.getAttributeValue(null, "value") else null
        maybeSkipTag(xpp)
        return Pair.create(type, ENCRYPTED)
    }

    private companion object {
        const val COMMON = "urn:mpeg:dash:mp4protection:2011"

        /** For whatever scheme. Without data Media3 drops it when it has read the first segment. */
        val ENCRYPTED = SchemeData(C.UUID_NIL, MimeTypes.VIDEO_MP4, ByteArray(0))
    }
}
