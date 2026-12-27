package dev.akash.skyplayer.keys

import android.net.Uri
import android.os.Looper
import android.util.Base64
import androidx.media3.common.C
import androidx.media3.common.DrmInitData
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.dash.manifest.DashManifest
import androidx.media3.exoplayer.dash.manifest.DashManifestParser
import androidx.media3.exoplayer.drm.DrmSession
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import dev.akash.skyplayer.Media3Log
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.SEGMENT_S
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.playlist
import dev.akash.skyplayer.errors.sound
import dev.akash.skyplayer.net.DrmKind
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.net.waitUntil
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowLog

private const val COMMON = "urn:mpeg:dash:mp4protection:2011"
private const val WIDEVINE = """<ContentProtection schemeIdUri="urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed"/>"""

/** A PlayReady box with a child in it, as channels have them. */
private const val PLAYREADY = """<ContentProtection schemeIdUri="urn:uuid:9a04f079-9840-4286-ab92-e65be0885f95" value="MSPR 2.0">
  <mspr:pro xmlns:mspr="urn:microsoft:playready">AAAA</mspr:pro></ContentProtection>"""

/** Keys in what a server sends: a DASH manifest and an HLS playlist, through the engine's own sources. */
@RunWith(RobolectricTestRunner::class)
internal class KeysInStreamsTest {
    private val net = NetworkBench()
    private val bench = ErrorBench(net)

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(net).around(bench)

    private val main = shadowOf(Looper.getMainLooper())

    private fun source(kind: StreamKind, keys: Map<String, String>, drm: DrmKind = DrmKind.CLEAR_KEY) =
        sourceOf(net.origin.at("/film"), kind, drm = drm, clearKeys = keys)

    // Which source asks the device for a MediaDrm.

    /** Has Media3 prepare the source as an ExoPlayer would, hands it to [use], and lets go of it. */
    private fun prepared(source: SkySource, drm: SpyDrm, use: (Timeline?) -> Unit = {}) {
        val network = net.open(source)
        val media = SourceFactory(source, network, drm = drm).create()
        var timeline: Timeline? = null
        val caller = MediaSource.MediaSourceCaller { _, it -> timeline = it }
        media.prepareSource(caller, PlayerId.UNSET, DefaultBandwidthMeter.getSingletonInstance(net.context))
        if (source.kind == StreamKind.DASH) {
            waitUntil("the manifest is there") {
                main.idle()
                timeline?.isEmpty == false
            }
        }
        use(timeline)
        media.releaseSource(caller)
        network.close()
    }

    @Test
    fun `each kind of source with keys asks for ClearKey, and lets go of it`() {
        net.origin.serve("/film", manifest(WIDEVINE).toByteArray())
        for (kind in StreamKind.entries) {
            val drm = SpyDrm()
            prepared(source(kind, mapOf(ID_1 to KEY_1)), drm) { assertFalse(drm.isFree) }
            assertEquals(kind.name, listOf(C.CLEARKEY_UUID), drm.schemes)
            assertTrue(kind.name, drm.isFree)
        }
    }

    @Test
    fun `no source without keys does`() {
        net.origin.serve("/film", manifest(WIDEVINE).toByteArray())
        val drm = SpyDrm()
        for (kind in StreamKind.entries) prepared(source(kind, emptyMap(), DrmKind.NONE), drm)
        assertEquals(emptyList<UUID>(), drm.schemes)
    }

    // What becomes of a DASH manifest.

    private fun manifest(protection: String) = """<?xml version="1.0"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" xmlns:cenc="urn:mpeg:cenc:2013" type="static" minBufferTime="PT2S"
    mediaPresentationDuration="PT30S" profiles="urn:mpeg:dash:profile:isoff-live:2011">
  <Period>
    <AdaptationSet contentType="video" mimeType="video/mp4">
      $protection
      <Representation id="1" bandwidth="1000000" width="1280" height="720" codecs="avc1.64001f">
        <SegmentTemplate initialization="init.mp4" media="${'$'}Number${'$'}.m4s" startNumber="1" duration="10" />
      </Representation>
    </AdaptationSet>
    <AdaptationSet contentType="audio" mimeType="audio/mp4">
      <Representation id="2" bandwidth="128000" codecs="mp4a.40.2">
        <SegmentTemplate initialization="sound.mp4" media="s${'$'}Number${'$'}.m4s" startNumber="1" duration="10" />
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>"""

    private fun common(id: String?) =
        """<ContentProtection schemeIdUri="$COMMON" value="cbcs"${if (id == null) "" else """ cenc:default_KID="$id""""}/>"""

    /** What a manifest says of its key, and whether Media3 by itself takes the track for an encrypted one. */
    private val manifests = mapOf(
        common("11111111-1111-1111-1111-111111111111") to true,
        common(null) to false,
        common("00000000-0000-0000-0000-000000000000") to false,
        common(null) + PLAYREADY + WIDEVINE to true,
        WIDEVINE to true,
        """<ContentProtection schemeIdUri="urn:uuid:00000000-1111-2222-3333-444444444444"/>""" to false,
        """<ContentProtection/>""" to false,
    )

    private fun DashManifest.locks(): List<DrmInitData?> =
        getPeriod(0).adaptationSets.map { it.representations.single().format.drmInitData }

    private fun DashManifestParser.read(text: String) = parse(Uri.parse("http://films.example/film"), text.byteInputStream())

    @Test
    fun `with the source's keys a track plays whatever its manifest calls the key`() {
        for ((protection, isEncrypted) in manifests) {
            val byMedia3 = DashManifestParser().read(manifest(protection)).locks()
            assertEquals(protection, isEncrypted, byMedia3.first() != null)

            net.origin.serve("/film", manifest(protection).toByteArray())
            val drm = SpyDrm()
            prepared(source(StreamKind.DASH, mapOf(ID_1 to KEY_1)), drm) { timeline ->
                val (picture, sound) = (timeline!!.getWindow(0, Timeline.Window()).manifest as DashManifest).locks()
                assertNull(protection, sound)
                // As Media3 puts it together when the first segment says nothing of its own.
                val lock = DrmInitData.createSessionCreationData(picture, null)
                assertNotNull(protection, lock)
                assertEquals(protection, if (COMMON in protection) "cbcs" else null, lock!!.schemeType)
            }
        }
    }

    @Test
    fun `an ID without dashes doesn't end the manifest`() {
        val text = manifest(common(ID_1))
        assertThrows(IllegalArgumentException::class.java) { DashManifestParser().read(text) }
        net.origin.serve("/film", text.toByteArray())
        prepared(source(StreamKind.DASH, mapOf(ID_1 to KEY_1)), SpyDrm()) { assertFalse(it!!.isEmpty) }
    }

    @Test
    fun `an encrypted track of a source without a usable key is taken by nobody`() {
        val source = source(StreamKind.DASH, mapOf(ID_1 to "nonsense"))
        val keys = SourceKeys(source, { throw AssertionError("no licence server") }, SpyDrm())
        val lock = keys.manifests().read(manifest(common(null))).locks().first()
        assertNull(keys.sessions())
        // What Media3 has where there is none, says so: the player fails with `drm`.
        val format = PICTURE_FORMAT.buildUpon().setDrmInitData(lock).build()
        val manager = DrmSessionManager.DRM_UNSUPPORTED
        assertEquals(C.CRYPTO_TYPE_UNSUPPORTED, manager.getCryptoType(format))
        assertEquals(DrmSession.STATE_ERROR, manager.acquireSession(null, format)!!.state)
    }

    // Keys written into an HLS playlist.

    private val key = ByteArray(16) { (it * 17).toByte() }

    private fun encrypted(bytes: ByteArray, number: Int): ByteArray {
        // The number of a segment is what it begins with, where the playlist doesn't say (RFC 8216, 5.2).
        val start = ByteArray(16).also { it[15] = number.toByte() }
        return Cipher.getInstance("AES/CBC/PKCS5Padding")
            .apply { init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(start)) }
            .doFinal(bytes)
    }

    private fun serveEncrypted(keyAddress: String) {
        val list = playlist(3).decodeToString()
            .replaceFirst("#EXTINF", "#EXT-X-KEY:METHOD=AES-128,URI=\"$keyAddress\"\n#EXTINF")
        net.origin.serve("/list.m3u8", list.toByteArray())
        for (number in 0..2) net.origin.serve("/$number.aac", encrypted(sound(SEGMENT_S), number))
    }

    private val inBase64 = Base64.encodeToString(key, Base64.NO_WRAP)

    @Test
    fun `a key in the playlist itself decrypts it, and one on the server too`() {
        net.origin.serve("/key", key)
        val addresses = listOf(
            "data:text/plain;base64,$inBase64", "data:application/octet-stream;base64,$inBase64", "DATA:;base64,$inBase64", "/key",
        )
        for (address in addresses) {
            serveEncrypted(address)
            bench.open("/list.m3u8", StreamKind.HLS)
            bench.runUntilEnded()
            assertEquals(address, emptyList<Any>(), bench.errors)
            bench.close()
        }
        assertEquals(1, net.origin.askedFor("/key").size)
    }

    @Test
    fun `a key that is none fails, and nobody says it`() {
        Media3Log.install()
        for (address in listOf("data:text/plain;base64,$inBase64!secret", "data:secret", "data:text/plain;base64,c2VjcmV0")) {
            serveEncrypted(address)
            bench.open("/list.m3u8", StreamKind.HLS)
            val failure = failureOf(bench.runUntilError())
            assertFalse(failure.message, failure.message.contains("data:") || failure.message.contains("secret"))
            bench.close()
        }
        for (secret in listOf("secret", inBase64, "c2VjcmV0")) {
            assertEquals(emptyList<Any>(), ShadowLog.getLogs().filter { it.msg.orEmpty().contains(secret) }.map { it.tag })
        }
    }

    @Test
    fun `only a key may stand in the playlist`() {
        val list = playlist(2) { "data:audio/aac;base64,AAAA" }
        net.origin.serve("/list.m3u8", list)
        bench.open("/list.m3u8", StreamKind.HLS)
        assertEquals("unsupported", failureOf(bench.runUntilError()).kind.name.lowercase())
    }
}
