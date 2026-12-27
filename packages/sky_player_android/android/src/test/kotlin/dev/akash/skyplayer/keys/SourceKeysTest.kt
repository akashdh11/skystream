package dev.akash.skyplayer.keys

import android.os.Build
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.DrmInitData.SchemeData
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.drm.DrmSession
import androidx.media3.exoplayer.drm.DummyExoMediaDrm
import androidx.media3.exoplayer.drm.ExoMediaDrm
import androidx.media3.extractor.mp4.PsshAtomUtil
import androidx.media3.test.utils.FakeExoMediaDrm
import dev.akash.skyplayer.errors.Failure
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.net.DrmKind
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Role
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.one
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.util.Base64
import java.util.UUID
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.util.ReflectionHelpers

private val OURS = mapOf(ID_1 to KEY_1, ID_2 to KEY_2)

/** Which sessions a source gets, over Media3's own session manager and a real server. */
@RunWith(RobolectricTestRunner::class)
internal class SourceKeysTest {
    @get:Rule
    val net = NetworkBench()

    private val origin get() = net.origin

    private fun source(
        drm: DrmKind = DrmKind.CLEAR_KEY,
        keys: Map<String, String> = emptyMap(),
        licence: String? = null,
        licenceHeaders: Map<String, String> = emptyMap(),
    ) = sourceOf(
        "http://films.example/film.mpd",
        StreamKind.DASH,
        headers = mapOf("X-Theirs" to "yes"),
        licenceHeaders = licenceHeaders,
        drm = drm,
        licenceUri = licence,
        clearKeys = keys,
    )

    private fun keysOf(source: SkySource, drm: ExoMediaDrm.Provider): SourceKeys {
        val network = net.open(source)
        return SourceKeys(source, { network.source(Role.LICENCE).createDataSource() }, drm)
    }

    private fun sessionsOf(source: SkySource, drm: ExoMediaDrm.Provider) = Sessions(keysOf(source, drm).sessions()!!)

    /** What the player says of it. Nothing in there may be a secret or an address. */
    private fun failureIn(session: DrmSession): Failure {
        assertEquals(DrmSession.STATE_ERROR, session.state)
        val error = session.error!!
        // So it comes from a renderer or a loader.
        val failure = failureOf(ExoPlaybackException.createForSource(error, error.errorCode))
        assertEquals(FailureKindMessage.DRM, failure.kind)
        for (secret in listOf("films.example", KEY_1, "Bearer")) assertFalse(failure.message.contains(secret))
        return failure
    }

    // Who gets one.

    @Test
    fun `a source without keys needs no MediaDrm`() {
        val drm = SpyDrm()
        val none = listOf(
            source(DrmKind.NONE),
            source(DrmKind.CLEAR_KEY),
            source(DrmKind.CLEAR_KEY, licence = " "),
            source(DrmKind.CLEAR_KEY, keys = mapOf("nonsense" to KEY_1, ID_1 to "nonsense")),
        )
        for (source in none) assertNull(keysOf(source, drm).sessions())
        assertEquals(emptyList<UUID>(), drm.schemes)
    }

    @Test
    fun `keys are ClearKey's, whatever scheme the source names`() {
        for (kind in DrmKind.entries) {
            val drm = SpyDrm()
            val sessions = sessionsOf(source(kind, keys = OURS, licence = "http://films.example/licence"), drm)
            assertEquals(listOf(C.CLEARKEY_UUID), drm.schemes)
            sessions.read(PICTURE_FORMAT.locked(box(C.COMMON_PSSH_UUID)))
            assertEquals(ClearKeys.of(OURS)!!.licence().decodeToString(), drm.licences.single())
            sessions.release()
        }
        assertEquals(emptyList<Any>(), origin.asked)
    }

    @Test
    fun `a device that doesn't know the scheme says so before a track is taken`() {
        val sessions = sessionsOf(source(keys = OURS)) { DummyExoMediaDrm() }
        val encrypted = PICTURE_FORMAT.locked(box(C.COMMON_PSSH_UUID))
        assertEquals(C.CRYPTO_TYPE_UNSUPPORTED, sessions.manager.getCryptoType(encrypted))
        sessions.release()
    }

    // The source's own keys.

    private fun commonBox(vararg ids: UUID) = SchemeData(
        C.COMMON_PSSH_UUID, MimeTypes.VIDEO_MP4, PsshAtomUtil.buildPsshAtom(C.COMMON_PSSH_UUID, ids, null),
    )

    @Test
    fun `picture and sound with a key each share one session, and so does a channel's next key`() {
        val drm = SpyDrm()
        val sessions = sessionsOf(source(keys = OURS), drm)
        val picture = sessions.read(PICTURE_FORMAT.locked(commonBox(UUID(1, 1))))
        val sound = sessions.read(SOUND_FORMAT.locked(commonBox(UUID(2, 2))))
        val later = sessions.read(PICTURE_FORMAT.locked(commonBox(UUID(3, 3))))
        assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, picture.state)
        assertSame(picture, sound)
        assertSame(picture, later)
        assertEquals(1, drm.opened)
        assertEquals(1, drm.licences.size)
        sessions.release()
    }

    @Test
    fun `whatever a stream names, the session is asked for with our keys' IDs`() {
        val ours = commonBox(*ClearKeys.of(OURS)!!.ids.toTypedArray()).data!!
        val named = mapOf(
            "Widevine only" to arrayOf(box(C.WIDEVINE_UUID)),
            "PlayReady and Widevine" to arrayOf(box(C.PLAYREADY_UUID), box(C.WIDEVINE_UUID)),
            "all three" to arrayOf(commonBox(UUID(1, 1)), box(C.PLAYREADY_UUID), box(C.WIDEVINE_UUID)),
            "a scheme without data" to arrayOf(SchemeData(C.WIDEVINE_UUID, MimeTypes.VIDEO_MP4, null)),
            "a box that Android's ClearKey can't read" to
                arrayOf(SchemeData(C.COMMON_PSSH_UUID, MimeTypes.VIDEO_MP4, PsshAtomUtil.buildPsshAtom(C.COMMON_PSSH_UUID, ByteArray(4)))),
            "nothing" to emptyArray(),
            "an ID in a Matroska file" to arrayOf(SchemeData(C.UUID_NIL, MimeTypes.VIDEO_WEBM, ByteArray(16))),
        )
        for ((what, schemes) in named) {
            val drm = SpyDrm()
            val sessions = sessionsOf(source(keys = OURS), drm)
            val format = PICTURE_FORMAT.locked(*schemes, type = C.CENC_TYPE_cbcs)
            assertEquals(what, drm.cryptoType, sessions.manager.getCryptoType(format))
            assertEquals(what, DrmSession.STATE_OPENED_WITH_KEYS, sessions.read(format).state)
            val asked = drm.asked.single().single()
            assertTrue(what, asked.matches(C.CLEARKEY_UUID))
            assertTrue(what, ours.contentEquals(asked.data))
            sessions.release()
        }
    }

    @Test
    fun `a way to encrypt that Android doesn't know is no track to take`() {
        val sessions = sessionsOf(source(keys = OURS), SpyDrm())
        val format = PICTURE_FORMAT.locked(commonBox(UUID(1, 1)), type = C.CENC_TYPE_cens)
        assertEquals(C.CRYPTO_TYPE_UNSUPPORTED, sessions.manager.getCryptoType(format))
        sessions.release()
    }

    @Test
    fun `clear tracks and clear parts of a track don't wait for a key`() {
        val drm = SpyDrm()
        val sessions = sessionsOf(source(keys = OURS), drm)
        assertEquals(C.CRYPTO_TYPE_NONE, sessions.manager.getCryptoType(SOUND_FORMAT))
        assertNull(sessions.manager.acquireSession(null, SOUND_FORMAT))
        assertEquals(0, drm.opened)
        assertTrue(sessions.read(PICTURE_FORMAT.locked(commonBox(UUID(1, 1)))).playClearSamplesWithoutKeys())
        sessions.release()
    }

    @Test
    fun `a device with a single session has it again for each ExoPlayer`() {
        val drm = SpyDrm(sessions = 1)
        val keys = keysOf(source(keys = OURS), drm)
        repeat(10) {
            val sessions = Sessions(keys.sessions()!!)
            assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, sessions.read(PICTURE_FORMAT.locked(box(C.WIDEVINE_UUID))).state)
            assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, sessions.read(SOUND_FORMAT.locked(box(C.WIDEVINE_UUID))).state)
            sessions.release()
            assertEquals(0, drm.open)
            assertTrue(drm.isFree)
        }
        assertEquals(10, drm.opened)
    }

    @Test
    fun `each media source has a manager of its own, for a playback thread may be given up`() {
        val keys = keysOf(source(keys = OURS), SpyDrm())
        assertNotSame(Sessions(keys.sessions()!!).manager, Sessions(keys.sessions()!!).manager)
    }

    @Test
    fun `below Android 8,1 the keys survive the other Base64`() {
        val adjust = Class.forName("androidx.media3.exoplayer.drm.ClearKeyUtil")
            .getMethod("adjustResponseData", ByteArray::class.java)
            .apply { isAccessible = true }
        val now = Build.VERSION.SDK_INT
        ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", 26)
        val adjusted = try {
            adjust(null, ClearKeys.of(OURS)!!.licence()) as ByteArray
        } finally {
            ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", now)
        }
        val keys = JSONObject(adjusted.decodeToString()).getJSONArray("keys")
        // Android's own code for that wants the old alphabet, and no `=` at the end.
        fun hex(text: String) = Base64.getDecoder().decode(text.also { assertFalse(it.contains('=')) }).toHexString()
        val read = List(keys.length()) { keys.getJSONObject(it) }.associate {
            assertEquals("oct", it.getString("kty"))
            hex(it.getString("kid")) to hex(it.getString("k"))
        }
        assertEquals(OURS, read)
        assertTrue(adjusted.decodeToString().run { contains('+') && contains('/') })
    }

    // A licence server.

    private val widevine = PICTURE_FORMAT.locked(box(C.WIDEVINE_UUID, "picture"))

    @Test
    fun `Widevine's licence comes from the source's address, with the licence's headers alone and its type`() {
        origin.serve("/licence", "licence".toByteArray())
        val drm = SpyDrm()
        val headers = mapOf("Authorization" to "Bearer made-up", "content-type" to "application/x-theirs")
        val source = source(DrmKind.WIDEVINE, licence = origin.at("/licence"), licenceHeaders = headers)
        val sessions = sessionsOf(source, drm)
        // The manifest names a server, too.
        val scheme = box(C.WIDEVINE_UUID, "picture", address = origin.at("/manifests"))
        assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, sessions.read(PICTURE_FORMAT.locked(scheme)).state)

        assertEquals(listOf(C.WIDEVINE_UUID), drm.schemes)
        assertEquals(listOf("licence"), drm.licences)
        val asked = origin.asked.single()
        assertEquals("/licence", asked.url.encodedPath)
        assertEquals("POST", asked.method)
        assertEquals("challenge", asked.body?.utf8())
        assertNull("the source's own", asked.one("X-Theirs"))
        assertEquals("Bearer made-up", asked.one("Authorization"))
        assertEquals("application/x-theirs", asked.one("Content-Type"))
        sessions.release()
    }

    @Test
    fun `Widevine has a session for each key, and Media3's type where the source names none`() {
        origin.serve("/licence", "licence".toByteArray())
        val drm = SpyDrm()
        val sessions = sessionsOf(source(DrmKind.WIDEVINE, licence = origin.at("/licence")), drm)
        val picture = sessions.read(widevine)
        val sound = sessions.read(SOUND_FORMAT.locked(box(C.WIDEVINE_UUID, "sound")))
        assertNotSame(picture, sound)
        assertSame(picture, sessions.read(widevine))
        assertEquals(2, drm.opened)
        assertEquals(listOf("application/octet-stream", "application/octet-stream"), origin.asked.map { it.one("Content-Type") })
        sessions.release()
        assertEquals(0, drm.open)
        assertTrue(drm.isFree)
    }

    @Test
    fun `without an address the manifest's server is asked, and without both it fails`() {
        origin.serve("/manifests", "licence".toByteArray())
        val sessions = sessionsOf(source(DrmKind.WIDEVINE), SpyDrm())
        val named = PICTURE_FORMAT.locked(box(C.WIDEVINE_UUID, "picture", address = origin.at("/manifests")))
        assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, sessions.read(named).state)
        failureIn(sessions.read(SOUND_FORMAT.locked(box(C.WIDEVINE_UUID, "sound"))))
        sessions.release()
    }

    @Test
    fun `ClearKey without keys has them from its licence server, for each ID`() {
        origin.serve("/licence", ClearKeys.of(OURS)!!.licence())
        val drm = SpyDrm()
        val sessions = sessionsOf(source(DrmKind.CLEAR_KEY, licence = origin.at("/licence")), drm)
        sessions.read(PICTURE_FORMAT.locked(commonBox(UUID(1, 1))))
        sessions.read(SOUND_FORMAT.locked(commonBox(UUID(2, 2))))
        assertEquals(listOf(C.CLEARKEY_UUID), drm.schemes)
        assertEquals(listOf("application/json", "application/json"), origin.asked.map { it.one("Content-Type") })
        assertEquals(ClearKeys.of(OURS)!!.licence().decodeToString(), drm.licences.first())
        // The server is asked for the stream's IDs: ours are nobody's.
        assertEquals(listOf(UUID(1, 1), UUID(2, 2)), drm.asked.map { idIn(it.single()) })
        sessions.release()
    }

    private fun idIn(scheme: SchemeData) = PsshAtomUtil.parsePsshAtom(scheme.data!!)!!.keyIds!!.single()

    @Test
    fun `a licence server that says no is asked once, and it fails with the status`() {
        origin.on("/licence") { MockResponse(code = 403) }
        val source = source(DrmKind.WIDEVINE, licence = origin.at("/licence"))
        val sessions = sessionsOf(source, SpyDrm())
        assertEquals(403, failureIn(sessions.read(widevine)).httpStatus)
        assertEquals(1, origin.asked.size)
        sessions.release()
    }

    @Test
    fun `one that breaks off is asked once more`() {
        origin.on("/licence") { MockResponse.Builder().onResponseStart(SocketEffect.CloseSocket()).build() }
        val broken = sessionsOf(source(DrmKind.WIDEVINE, licence = origin.at("/licence")), SpyDrm())
        failureIn(broken.read(widevine))
        broken.release()

        // Busy at first.
        origin.on("/busy") {
            if (origin.askedFor("/busy").size < 2) MockResponse(code = 503) else MockResponse(body = "licence")
        }
        val busy = sessionsOf(source(DrmKind.WIDEVINE, licence = origin.at("/busy")), SpyDrm())
        assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, busy.read(widevine).state)
        assertEquals(2, origin.askedFor("/busy").size)
        busy.release()
    }

    @Test
    fun `an address that is none fails like a key that is missing`() {
        for (nonsense in listOf("no address", "://", "ftp://films.example/licence", "\u0000")) {
            val sessions = sessionsOf(source(DrmKind.WIDEVINE, licence = nonsense), SpyDrm())
            failureIn(sessions.read(widevine))
            sessions.release()
        }
    }

    @Test
    fun `a device's first certificate comes without the source's headers`() {
        val certificate = FakeExoMediaDrm.VALID_PROVISION_RESPONSE.toByteArray()
        origin.serve("/licence", "licence".toByteArray())
        origin.serve("/certificate", certificate)
        val drm = SpyDrm(
            fake = FakeExoMediaDrm.Builder().setEnforceValidKeyResponses(false).setProvisionsRequired(1).build(),
            makersServer = origin.at("/certificate", host = "localhost"),
        )
        val headers = mapOf("Authorization" to "Bearer made-up")
        val source = source(DrmKind.WIDEVINE, licence = origin.at("/licence"), licenceHeaders = headers)
        val sessions = sessionsOf(source, drm)
        assertEquals(DrmSession.STATE_OPENED_WITH_KEYS, sessions.read(widevine).state)
        val asked = origin.askedFor("/certificate").single()
        assertNull(asked.one("Authorization"))
        assertNull(asked.one("X-Theirs"))
        assertEquals("Bearer made-up", origin.askedFor("/licence").single().one("Authorization"))
        sessions.release()
    }
}
