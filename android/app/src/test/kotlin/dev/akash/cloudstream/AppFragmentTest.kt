package dev.akash.skystream

import android.content.Context
import android.content.res.AssetManager
import android.os.Bundle
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import com.bbflight.background_downloader.BDPlugin
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterFragment
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineGroup
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import io.flutter.embedding.engine.loader.FlutterLoader
import java.nio.ByteBuffer
import java.util.concurrent.ForkJoinPool
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.android.controller.ActivityController

/**
 * The screen's engine and the one without a screen come from one group, whoever is first, and the
 * screen's is made as Flutter would make it for the fragment. Flutter's native side is played.
 */
@RunWith(RobolectricTestRunner::class)
class AppFragmentTest {
    private val played = mutableListOf<PlayedNative>()
    private val app: Context get() = RuntimeEnvironment.getApplication()

    @Before fun playFlutter() {
        FlutterInjector.setInstance(
            FlutterInjector.Builder()
                .setFlutterLoader(PlayedLoader())
                .setFlutterJNIFactory(
                    object : FlutterJNI.Factory() {
                        override fun provideFlutterJNI() = PlayedNative(played).also(played::add)
                    }
                )
                .build()
        )
    }

    /**
     * No test may leave an engine. One that does ends it here all the same: the group lives as long
     * as the process, and the next test would be spawned from it.
     */
    @After fun endAll() {
        val left = played.filter { it.isAttached }
        left.forEach { FlutterEngine.engineForId(it.engineId)?.destroy() }
        FlutterInjector.reset()
        assertEquals(emptyList<Start?>(), left.map { it.start })
    }

    @Test fun thereIsOneGroupInTheProcess() {
        val activity = Robolectric.buildActivity(FragmentActivity::class.java).get()
        assertSame(EngineGroup.of(app), EngineGroup.of(activity))
    }

    @Test fun theAppsEngineRunsMainOnTheFragmentsRoute() {
        val screen = open("skystreamapp://open/library")
        val native = played.single()
        assertEquals(Start("main", null, null, isSpawned = false), native.start)
        assertEquals("flutter_assets", native.bundle)
        assertEquals("skystreamapp://open/library", native.route)
        screen.destroy()
    }

    @Test fun afterTheEngineWithoutAScreenItIsSpawnedFromThatOne() {
        val headless = headless()
        val screen = open("skystreamapp://open/library")
        assertEquals(
            listOf(
                Start("downloadsMain", HEADLESS, null, isSpawned = false),
                Start("main", null, "skystreamapp://open/library", isSpawned = true),
            ),
            played.map { it.start },
        )
        screen.destroy()
        assertTrue("the other engine goes on", played[0].isAttached)
        headless.destroy()
    }

    @Test fun theEngineWithoutAScreenIsSpawnedFromTheApps() {
        val screen = open("/")
        val headless = headless()
        assertEquals(listOf(false, true), played.map { it.start!!.isSpawned })
        screen.destroy()
        assertTrue("the loader outlives the app", played[1].isAttached)
        headless.destroy()
    }

    /** A link opened inside another app's task makes a second one beside the first. */
    @Test fun aSecondScreenOutlivesTheFirst() {
        val first = open("/")
        val second = open("skystreamapp://open/library")
        assertEquals(listOf(false, true), played.map { it.start!!.isSpawned })
        assertEquals("skystreamapp://open/library", played[1].start!!.route)
        first.destroy()
        assertEquals(listOf(false, true), played.map { it.isAttached })
        val third = open("/")
        assertTrue("the next one comes from the one that is left", played[2].start!!.isSpawned)
        second.destroy()
        third.destroy()
    }

    /** MainActivity registers them in configureFlutterEngine: here they would be there twice. */
    @Test fun noPluginIsRegisteredWithTheEngine() {
        val screen = open("/")
        assertFalse(fragmentOf(screen).flutterEngine!!.plugins.has(BDPlugin::class.java))
        screen.destroy()
    }

    /** Dart asks for what it had left, and has to wait until the fragment has handed it over. */
    @Test fun dartWaitsForItsRestorationData() {
        val screen = open("/")
        assertTrue(fragmentOf(screen).flutterEngine!!.restorationChannel.waitForRestorationData)
        screen.destroy()
    }

    @Test fun theEngineEndsWithItsFragmentEachTime() {
        repeat(3) {
            val screen = open("/")
            assertEquals(1, played.count { it.isAttached })
            screen.destroy()
            assertEquals(0, played.count { it.isAttached })
        }
        assertEquals(3, played.size)
        assertTrue("none was made from one that has ended", played.none { it.start!!.isSpawned })
    }

    /** A link is followed once: not again when Android brings the screen back, days later. */
    @Test fun aRestoredFragmentDoesNotFollowItsLinkAgain() {
        val first = open("skystreamapp://open/library")
        // The part of a start that runs Dart: the rest needs a view.
        fragmentOf(first).onStart()
        assertEquals("skystreamapp://open/library", played.single().route)
        val saved = Bundle()
        first.saveInstanceState(saved)
        first.destroy()

        val second = Robolectric.buildActivity(FragmentActivity::class.java).create(saved)
        assertEquals("/", fragmentOf(second).initialRoute)
        second.destroy()
    }

    /** After a kill Android brings the fragment back by its class, before MainActivity makes one. */
    @Test fun aRestoredFragmentKeepsItsRouteAndItsGroup() {
        val first = open("skystreamapp://open/library")
        val before = fragmentOf(first)
        val saved = Bundle()
        first.saveInstanceState(saved)
        first.destroy()

        val headless = headless()
        val second = Robolectric.buildActivity(FragmentActivity::class.java).create(saved)
        assertNotSame(before, fragmentOf(second))
        assertEquals(
            Start("main", null, "skystreamapp://open/library", isSpawned = true),
            played.last().start,
        )
        second.destroy()
        headless.destroy()
    }

    private fun headless(): FlutterEngine = EngineGroup.of(app).createAndRunEngine(
        FlutterEngineGroup.Options(app)
            .setDartEntrypoint(DartEntrypoint("flutter_assets", HEADLESS, "downloadsMain"))
            .setAutomaticallyRegisterPlugins(false)
    )

    /** An activity with the fragment as MainActivity builds it, up to its engine: it has no view. */
    private fun open(route: String): ActivityController<FragmentActivity> {
        val screen = Robolectric.buildActivity(FragmentActivity::class.java).create()
        val fragment = AppFragment.builder().initialRoute(route).build<FlutterFragment>()
        screen.get().supportFragmentManager.beginTransaction()
            .add(fragment, "app")
            .setMaxLifecycle(fragment, Lifecycle.State.CREATED)
            .commitNow()
        return screen
    }

    private fun fragmentOf(screen: ActivityController<FragmentActivity>) =
        screen.get().supportFragmentManager.findFragmentByTag("app") as AppFragment

    private companion object {
        const val HEADLESS = "package:skystream/common/downloads/headless/headless.dart"
    }
}

/** What the native side was asked to run; the route as a spawn gets it. */
private data class Start(
    val function: String?,
    val library: String?,
    val route: String?,
    val isSpawned: Boolean,
)

/** Finds everything at once, and would register the plugins as the app's manifest lets it. */
private class PlayedLoader : FlutterLoader(FlutterJNI(), ForkJoinPool.commonPool()) {
    override fun initialized() = true
    override fun startInitialization(applicationContext: Context) = Unit
    override fun ensureInitializationComplete(applicationContext: Context, args: Array<String>?) = Unit
    override fun findAppBundlePath() = "flutter_assets"
    override fun automaticallyRegisterPlugins() = true
}

private class PlayedNative(private val all: MutableList<PlayedNative>) : FlutterJNI() {
    var start: Start? = null
        private set
    var bundle: String? = null
        private set
    var engineId = 0L
        private set

    /** The first route as the first engine of a group gets it, over its channel. */
    var route: String? = null
        private set
    private var isThere = false

    override fun isAttached() = isThere

    override fun attachToNative() {
        isThere = true
    }

    override fun detachFromNativeAndReleaseResources() {
        isThere = false
    }

    override fun runBundleAndSnapshotFromLibrary(
        bundlePath: String,
        entrypointFunctionName: String?,
        pathToEntrypointFunction: String?,
        assetManager: AssetManager,
        entrypointArgs: List<String>?,
        engineId: Long,
    ) {
        check(start == null) { "it runs already" }
        bundle = bundlePath
        this.engineId = engineId
        start = Start(entrypointFunctionName, pathToEntrypointFunction, null, isSpawned = false)
    }

    override fun spawn(
        entrypointFunctionName: String?,
        pathToEntrypointFunction: String?,
        initialRoute: String?,
        entrypointArgs: List<String>?,
        engineId: Long,
    ): FlutterJNI = PlayedNative(all).also {
        it.isThere = true
        it.engineId = engineId
        it.start =
            Start(entrypointFunctionName, pathToEntrypointFunction, initialRoute, isSpawned = true)
        all.add(it)
    }

    override fun dispatchPlatformMessage(
        channel: String,
        message: ByteBuffer?,
        position: Int,
        responseId: Int,
    ) {
        if (channel != "flutter/navigation" || message == null) return
        val text = ByteArray(position).also { bytes ->
            message.duplicate().apply { rewind() }.get(bytes)
        }.decodeToString()
        val call = org.json.JSONObject(text)
        if (call.getString("method") == "setInitialRoute") route = call.getString("args")
    }

    override fun dispatchEmptyPlatformMessage(channel: String, responseId: Int) = Unit
}
