package dev.akash.skyplayer

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Looper
import android.util.Log
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.pigeon.AssRenderingMessage
import dev.akash.skyplayer.pigeon.BudgetMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.DeinterlaceModeMessage
import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.PassthroughModeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SkyPlayerHostApi
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.SubtitleEdgeMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage
import dev.akash.skyplayer.pigeon.SubtitleStyleMessage
import dev.akash.skyplayer.pigeon.ToneMappingMessage
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage
import dev.akash.skyplayer.screen.FakeTv
import dev.akash.skyplayer.store.isGone
import dev.akash.skyplayer.store.playedFilm
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import java.io.IOException
import java.lang.reflect.Proxy
import java.time.Duration
import java.util.concurrent.CountDownLatch
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowLog

/** In every address and header the tests hand in, so that it is found wherever one leaks. */
private const val SECRET = "s3cr3t"

@RunWith(RobolectricTestRunner::class)
class SkyPlayerAndroidPluginTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    /** What is opened here never comes further than that. The rest is [SkyPlayerTest]'s. */
    private val network = CountDownLatch(1)
    @get:Rule
    val folder = TemporaryFolder()
    private lateinit var tools: Tools
    private val plugin = SkyPlayerAndroidPlugin { context -> Tools(context, openNetwork = { _, _, _ -> noNetwork() }).also { tools = it } }
    private val dart = FakeDart().apply { engine.plugins.add(plugin) }

    private val headers = mapOf("Cookie" to SECRET)
    private val subtitle = SubtitleMessage(uri = "https://host.test/$SECRET.srt", headers = headers)
    private val source = SourceMessage(
        kind = SourceKindMessage.REMOTE,
        uri = "https://host.test/film.mp4?token=$SECRET",
        mediaType = MediaTypeMessage.PROGRESSIVE,
        headers = headers,
        clearKeys = mapOf(SECRET to SECRET),
        drm = DrmSchemeMessage.WIDEVINE,
        licenseHeaders = headers,
        subtitles = listOf(subtitle),
        isKnownFilm = false,
        licenseUri = "https://host.test/licence?token=$SECRET",
    )
    private val budget = BudgetMessage(
        maxBytes = 1000000,
        minBufferMs = 1000,
        maxBufferMs = 2000,
        startBufferMs = 500,
        afterRebufferMs = 500,
        backBufferMs = 0,
        diskCacheBytes = 0,
    )

    private fun noNetwork(): SourceNetwork {
        network.await()
        throw IOException()
    }

    @After
    fun letTheNetworkGo() = network.countDown()

    private fun request(openId: Long, startMs: Long? = null, autoPlay: Boolean = true) = OpenRequest(
        openId = openId,
        keepPicture = false,
        source = source,
        autoPlay = autoPlay,
        budget = budget,
        preferences = TrackPreferencesMessage(
            audioLanguages = emptyList(),
            subtitleLanguages = emptyList(),
            subtitles = SubtitleSelectionMessage.AUTO,
            avoidCommentary = true,
        ),
        startMs = startMs,
    )

    /** Every call that Dart can make to a player. */
    private val everyCall: Map<String, Array<Any?>> = mapOf(
        "capabilities" to arrayOf(),
        "capabilitiesFor" to arrayOf(source),
        "configure" to arrayOf(
            OptionsMessage(
                decoderMode = DecoderModeMessage.AUTO,
                passthrough = PassthroughModeMessage.AUTO,
                tunneling = false,
                frameRateMatching = FrameRateMatchingMessage.OFF,
                toneMapping = ToneMappingMessage.AUTO,
                deinterlace = DeinterlaceModeMessage.AUTO,
                seekPreviews = false,
                dohAddresses = emptyList(),
                dohUrl = "https://dns.test/$SECRET",
            ),
        ),
        "open" to arrayOf(request(openId = 1)),
        "preload" to arrayOf(source, budget),
        "goOnFrom" to arrayOf(source),
        "stop" to arrayOf(),
        "play" to arrayOf(),
        "pause" to arrayOf(),
        "seekTo" to arrayOf(1L, 1000L, false),
        "seekToLiveEdge" to arrayOf(),
        "setScrubbing" to arrayOf(true),
        "seekPreview" to arrayOf(1000L, 320L),
        "frameStep" to arrayOf(false),
        "setRate" to arrayOf(1.5),
        "setVolume" to arrayOf(0.5),
        "selectTrack" to arrayOf(TrackTypeMessage.AUDIO, "a:0:0"),
        "selectSecondarySubtitle" to arrayOf(null),
        "addSubtitle" to arrayOf(subtitle),
        "setSubtitleStyle" to arrayOf(
            SubtitleStyleMessage(
                fontScale = 1.0,
                bold = false,
                italic = false,
                textArgb = 0xFFFFFFFF,
                edge = SubtitleEdgeMessage.OUTLINE,
                edgeArgb = 0xFF000000,
                edgeSize = 2.0,
                backgroundArgb = 0,
                backgroundRadius = 0.0,
                windowArgb = 0,
                bottomOffsetFraction = 0.0,
                assRendering = AssRenderingMessage.FILE_STYLE,
            ),
        ),
        "setSubtitleInsets" to arrayOf(0.1, 0.2, 0.3),
        "setSubtitleEncoding" to arrayOf("windows-1251"),
        "setDelays" to arrayOf(0L, 500L),
        "setVideoFit" to arrayOf(VideoFitMessage.CROP),
        "setVideoTransform" to arrayOf(1.5, 0.0, 0.0),
        "enterPictureInPicture" to arrayOf(),
        "setAutoPip" to arrayOf(false),
        "setBackgroundPlayback" to arrayOf(true),
        "setMediaMetadata" to arrayOf(
            MediaMetadataMessage(
                title = "Film",
                hasNext = false,
                hasPrevious = false,
                canSeek = true,
                artworkUri = "https://host.test/poster.jpg?token=$SECRET",
            ),
        ),
        "stats" to arrayOf(),
        "dispose" to arrayOf(),
    )

    /** The players that have let go of what they held, in order. */
    private val letGo = mutableListOf<Long>()

    /** Makes a player that holds something until it lets go: an answer it owes. */
    private fun holdingPlayer(onLetGo: () -> Unit = {}): Long {
        val id = dart.create()
        plugin.players.getValue(id).answers.once(id) {
            letGo += it.getOrThrow()
            onLetGo()
        }
        return id
    }

    private fun detach() = dart.engine.plugins.remove(SkyPlayerAndroidPlugin::class.java)

    /** Each line of the log from [level] on, with what an exception says that goes along. */
    private fun logged(level: Int) =
        ShadowLog.getLogs().filter { it.type >= level }.map { listOfNotNull(it.msg, it.throwable).joinToString() }

    @Test
    fun `the calls below are all there are`() {
        val inBridge = SkyPlayerHostApi::class.java.declaredMethods.map { it.name }.toSet()
        assertEquals(inBridge - "create", everyCall.keys)
    }

    @Test
    fun `a new player says nothing before Dart's first call for it`() {
        val id = dart.create()
        // Nor later, by itself: what it posts may overtake the answer that tells its id.
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(1))
        assertEquals(listOf(FakeDart.Answer("create", listOf(id))), dart.heard)
    }

    @Test
    fun `a player answers every call once`() {
        val id = dart.create()
        for ((method, arguments) in everyCall) {
            val reply = dart.call(method, id, *arguments).single().reply
            assertEquals("$method: $reply", 1, reply?.size)
        }
    }

    @Test
    fun `a player that isn't there is an error, and no crash`() {
        for ((method, arguments) in everyCall) {
            assertEquals(
                method,
                listOf(FakeDart.Answer(method, listOf("no-player", "There is no player 9", null))),
                dart.call(method, 9L, *arguments),
            )
        }
    }

    @Test
    fun `no address, no header and no key gets into the log`() {
        val id = dart.create()
        for ((method, arguments) in everyCall) dart.call(method, id, *arguments)
        for ((method, arguments) in everyCall) dart.call(method, id, *arguments)
        assertEquals(emptyList<String>(), logged(Log.VERBOSE).filter { SECRET in it })
    }

    @Test
    fun `what goes wrong in a player reaches Dart without its words`() {
        val id = dart.create()
        dart.reply = { throw IllegalStateException("https://host.test/film.mp4?token=$SECRET") }
        val (code, message, details) = dart.call("open", id, request(openId = 1)).single().reply!!
        assertEquals("engine-fault", code)
        assertEquals("java.lang.IllegalStateException", message)
        assertFalse(details.toString(), SECRET in details.toString())
    }

    @Test
    fun `a message that Dart doesn't take is in the log, without Dart's words`() {
        val id = dart.create()
        val sink = plugin.players.getValue(id).sink
        val event = EventMessage(openId = 1, kind = EventKindMessage.DECODER_SELECTED)
        sink.event(event)
        assertEquals("Dart took it", emptyList<String>(), logged(Log.ERROR))

        dart.reply = { listOf("error", "Null check on https://host.test/film.mp4?token=$SECRET", null) }
        sink.event(event)
        dart.call("open", id, request(openId = 1))
        assertEquals(
            listOf("Player $id: Dart didn't take DECODER_SELECTED", "Player $id: Dart didn't take a snapshot"),
            logged(Log.ERROR),
        )
    }

    @Test
    fun `what a player says goes out under its own id`() {
        val older = dart.create()
        val newer = dart.create()
        for (id in listOf(older, newer, older)) {
            dart.heard.clear()
            dart.call("open", id, request(openId = 1))
            assertEquals(FakeDart.Said(id, dart.snapshots.single()), dart.heard.first())
            val event = EventMessage(openId = 1, kind = EventKindMessage.PIP_CHANGED, pipActive = true)
            plugin.players.getValue(id).sink.event(event)
            assertEquals(FakeDart.Said(id, event), dart.heard.last())
        }
    }

    @Test
    fun `opening shows at once, before the answer`() {
        val id = dart.create()
        dart.heard.clear()
        dart.call("open", id, request(openId = 5, startMs = 61000, autoPlay = false))

        val (snapshot) = dart.snapshots
        assertEquals(listOf(FakeDart.Said(id, snapshot), FakeDart.Answer("open", listOf(null))), dart.heard)
        assertEquals(PlaybackStateMessage.OPENING, snapshot.state)
        assertEquals(5L, snapshot.openId)
        assertEquals(61000L, snapshot.positionMs)
        assertTrue(snapshot.paused)
    }

    @Test
    fun `a seek is taken at once, with its number and its target`() {
        val id = dart.create()
        dart.call("open", id, request(openId = 5))
        dart.heard.clear()
        dart.call("seekTo", id, 3L, 42000L, false)

        val (snapshot) = dart.snapshots
        assertEquals(listOf(FakeDart.Said(id, snapshot), FakeDart.Answer("seekTo", listOf(null))), dart.heard)
        assertEquals(listOf(5L, 3L, 42000L), listOf(snapshot.openId, snapshot.seekId, snapshot.positionMs))

        // The number stays the last one taken, also in the next open.
        dart.call("open", id, request(openId = 6))
        assertEquals(listOf(6L, 3L, 0L), dart.snapshots.last().run { listOf(openId, seekId, positionMs) })
    }

    @Test
    fun `what it has no answer for yet is false, false and nothing`() {
        val id = dart.create()
        fun answer(method: String) = dart.call(method, id, *everyCall.getValue(method)).single().reply
        assertEquals(listOf(false), answer("goOnFrom"))
        assertEquals(listOf(false), answer("addSubtitle"))
        assertEquals(listOf(false), answer("enterPictureInPicture"))
        assertEquals(listOf(null), answer("seekPreview"))
    }

    @Test
    fun `it tells what this device can do, for any source`() {
        shadowOf(context.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        val expected = listOf(capabilitiesOf(isTv = true, Gates(), hasInterceptorHook = false))
        val id = dart.create()
        assertEquals(expected, dart.call("capabilities", id).single().reply)
        assertEquals(expected, dart.call("capabilitiesFor", id, source).single().reply)
    }

    @Test
    fun `it tells whether an extension may stand in the way of a source`() {
        val id = dart.create()
        SkyPlayerAndroidHooks.clientFor = { null }
        try {
            val expected = listOf(capabilitiesOf(isTv = false, Gates(), hasInterceptorHook = true))
            assertEquals(expected, dart.call("capabilities", id).single().reply)
        } finally {
            SkyPlayerAndroidHooks.clientFor = null
        }
    }

    @Test
    fun `open lets go of what its player had open, and of no other's`() {
        val first = holdingPlayer()
        val second = holdingPlayer()
        dart.call("open", first, request(openId = 1))
        assertEquals(listOf(first), letGo)
        dart.call("open", second, request(openId = 1))
        assertEquals(listOf(first, second), letGo)
    }

    @Test
    fun `dispose lets go of its player, and of no other`() {
        val first = holdingPlayer()
        val second = holdingPlayer()
        dart.call("dispose", first)
        assertEquals(listOf(first), letGo)
        dart.call("dispose", second)
        assertEquals(listOf(first, second), letGo)
    }

    @Test
    fun `a hot restart lets go of every player, and no id comes twice`() {
        val old = listOf(holdingPlayer(), holdingPlayer())
        dart.restart()
        assertEquals(old, letGo)
        for (id in old) assertEquals("no-player", dart.call("play", id).single().reply?.first())
        assertFalse(dart.create() in old)
    }

    private fun bindingOf(activity: Activity) = Proxy.newProxyInstance(
        javaClass.classLoader,
        arrayOf(ActivityPluginBinding::class.java),
    ) { _, method, _ -> if (method.name == "getActivity") activity else null } as ActivityPluginBinding

    @Test
    fun `the activity that Flutter tells of gives the keys it doesn't want to the film`() {
        val activity = Robolectric.buildActivity(Activity::class.java).create().get()
        plugin.onAttachedToActivity(bindingOf(activity))
        val film = MediaMetadataMessage("A film", hasNext = false, hasPrevious = false, canSeek = true)
        dart.call("open", dart.create(), request(openId = 1).copy(metadata = film))
        assertNotNull(activity.mediaController)
        plugin.onDetachedFromActivityForConfigChanges()
        assertNull(activity.mediaController)
        plugin.onReattachedToActivityForConfigChanges(bindingOf(activity))
        assertNotNull(activity.mediaController)
        plugin.onDetachedFromActivity()
        assertNull(activity.mediaController)
    }

    @Test
    fun `the display goes by the activity that Flutter tells of`() {
        FakeTv(24f, 60f).run {
            lateinit var tools: Tools
            val plugin = SkyPlayerAndroidPlugin { Tools(it).also { made -> tools = made } }
            FakeDart().engine.plugins.add(plugin)
            val activity = newActivity()
            val binding = bindingOf(activity)
            assertFalse(tools.display.hasChoice)
            plugin.onAttachedToActivity(binding)
            assertTrue(tools.display.hasChoice)
            plugin.onDetachedFromActivityForConfigChanges()
            assertFalse(tools.display.hasChoice)
            plugin.onReattachedToActivityForConfigChanges(binding)
            assertTrue(tools.display.hasChoice)
            plugin.onDetachedFromActivity()
            assertFalse(tools.display.hasChoice)
        }
    }

    @Test
    fun `every player hears whether the app is on the screen, also one that is made while it isn't`() {
        val old = dart.create()
        val controller = Robolectric.buildActivity(Activity::class.java).create()
        plugin.onAttachedToActivity(bindingOf(controller.get()))
        controller.start().resume()
        fun audience(id: Long) = plugin.players.getValue(id).presence.audience
        assertEquals(Audience.WATCHES, audience(old))
        controller.pause().stop()
        val new = dart.create()
        val said = dart.heard.filterIsInstance<FakeDart.Said>().filter { it.playerId == new }
        assertEquals("nothing is said before it is asked for something", emptyList<Any>(), said)
        dart.call("setBackgroundPlayback", new, true)
        dart.call("play", new)
        assertEquals(Audience.NOBODY, audience(old))
        assertEquals(Audience.LISTENS, audience(new))
        controller.restart().start()
        assertEquals(Audience.WATCHES, audience(old))
        assertEquals(Audience.WATCHES, audience(new))
        plugin.onDetachedFromActivity()
        assertEquals(Audience.NOBODY, audience(old))
    }

    @Test
    fun `detaching lets go of every player, and nobody listens after it`() {
        val old = listOf(holdingPlayer(), holdingPlayer())
        detach()
        assertEquals(old, letGo)
        assertEquals(listOf(FakeDart.Answer("play", null)), dart.call("play", old.first()))
    }

    @Test
    fun `what the last player has left goes with Dart, and with the engine`() {
        for (end in listOf(dart::restart, ::detach)) {
            val film = playedFilm(folder.root)
            val store = film.store!!
            tools.kept.take(this)
            tools.kept.keep(film, closer = this)
            assertFalse(store.isGone)
            end()
            assertTrue(store.isGone)
        }
    }

    @Test
    fun `a player that fails to let go stops neither the others nor Flutter`() {
        for (end in listOf(dart::restart, ::detach)) {
            letGo.clear()
            val players = listOf(
                holdingPlayer { throw IllegalStateException("https://host.test/film.mp4?token=$SECRET") },
                holdingPlayer(),
            )
            end()
            assertEquals(players, letGo)
            assertEquals(emptySet<Long>(), plugin.players.keys)
            val (failed) = players
            val said = logged(Log.ERROR).last()
            assertEquals("Player $failed didn't let go: java.lang.IllegalStateException", said.lines().first())
            assertTrue("It names the place", "SkyPlayerAndroidPluginTest" in said)
            assertFalse("It holds the words", SECRET in said)
        }
    }
}
