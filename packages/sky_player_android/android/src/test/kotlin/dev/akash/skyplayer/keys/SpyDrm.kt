package dev.akash.skyplayer.keys

import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.DrmInitData
import androidx.media3.common.DrmInitData.SchemeData
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.drm.DrmSession
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.drm.DrmSessionManagerProvider
import androidx.media3.exoplayer.drm.ExoMediaDrm
import androidx.media3.test.utils.FakeExoMediaDrm
import dev.akash.skyplayer.net.waitUntil
import java.time.Duration
import java.util.HashMap
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import org.robolectric.Shadows.shadowOf

/**
 * A device's `MediaDrm`, which is Media3's own fake one, and what was asked of it. It has only so many
 * sessions, takes every licence, and hands out itself: what isn't let go of is missing the next time.
 */
internal class SpyDrm(
    sessions: Int = 20,
    private val fake: FakeExoMediaDrm = FakeExoMediaDrm.Builder()
        .setEnforceValidKeyResponses(false)
        .setMaxConcurrentSessions(sessions)
        .build(),
    private val makersServer: String? = null,
) : ExoMediaDrm by fake, ExoMediaDrm.Provider {
    /** For which schemes somebody wanted one. */
    val schemes = CopyOnWriteArrayList<UUID>()

    /** What each licence was asked for with, and what came. */
    val asked = CopyOnWriteArrayList<List<SchemeData>>()
    val licences = CopyOnWriteArrayList<String>()

    /** How many sessions were opened, and how many of them are still open. */
    var opened = 0
        private set
    var open = 0
        private set

    /** Whether nobody has it any more. */
    val isFree get() = fake.referenceCount == 1

    override fun acquireExoMediaDrm(uuid: UUID): ExoMediaDrm {
        schemes += uuid
        fake.acquire()
        return this
    }

    override fun openSession(): ByteArray = fake.openSession().also {
        opened++
        open++
    }

    override fun closeSession(sessionId: ByteArray) {
        fake.closeSession(sessionId)
        open--
    }

    override fun getKeyRequest(
        scope: ByteArray,
        schemeDatas: List<SchemeData>?,
        keyType: Int,
        optionalParameters: HashMap<String, String>?,
    ): ExoMediaDrm.KeyRequest {
        asked += schemeDatas.orEmpty()
        // As Android has it: the address that the manifest names goes with the request.
        val address = schemeDatas?.firstNotNullOfOrNull { it.licenseServerUrl }.orEmpty()
        fake.getKeyRequest(scope, schemeDatas, keyType, optionalParameters)
        return ExoMediaDrm.KeyRequest("challenge".toByteArray(), address)
    }

    override fun provideKeyResponse(scope: ByteArray, response: ByteArray): ByteArray? {
        licences += response.decodeToString()
        return fake.provideKeyResponse(scope, response)
    }

    override fun getProvisionRequest() = fake.provisionRequest.let {
        if (makersServer == null) it else ExoMediaDrm.ProvisionRequest(it.data, makersServer)
    }
}

/** What an ExoPlayer does with one media source's sessions. The test's thread is its playback thread. */
internal class Sessions(provider: DrmSessionManagerProvider) {
    val manager: DrmSessionManager = provider.get(MediaItem.EMPTY)
    private val held = mutableListOf<DrmSession>()

    init {
        manager.setPlayer(Looper.getMainLooper(), PlayerId.UNSET)
        manager.prepare()
    }

    /** A renderer reads [format]: gives its session when that has its keys, or an error. */
    fun read(format: Format): DrmSession {
        val session = manager.acquireSession(null, format)!!
        held += session
        waitUntil("the session has its keys, or an error") {
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(20))
            session.state == DrmSession.STATE_OPENED_WITH_KEYS || session.state == DrmSession.STATE_ERROR
        }
        return session
    }

    /** The ExoPlayer is released. */
    fun release() {
        held.forEach { it.release(null) }
        held.clear()
        manager.release()
    }
}

internal val PICTURE_FORMAT: Format = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).build()
internal val SOUND_FORMAT: Format = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AAC).build()

/** This, encrypted as [type] says and with [schemes] named. */
internal fun Format.locked(vararg schemes: SchemeData, type: String? = C.CENC_TYPE_cenc): Format =
    buildUpon().setDrmInitData(DrmInitData(type, *schemes)).build()

internal fun box(scheme: UUID, data: String = "made up", address: String? = null) =
    SchemeData(scheme, address, MimeTypes.VIDEO_MP4, data.toByteArray())
