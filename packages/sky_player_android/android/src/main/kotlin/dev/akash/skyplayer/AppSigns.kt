package dev.akash.skyplayer

import android.app.Activity
import android.app.Application
import android.content.BroadcastReceiver
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.os.Bundle
import android.os.PowerManager

/**
 * Hears from Android whether the app is on the screen, and tells the [stage]. It is for the activity that Flutter
 * draws in: another one of the app, such as a page to sign in on, covers that like another app does.
 *
 * It must be closed with the engine. For the main thread.
 */
internal class AppSigns(
    context: Context,
    private val stage: Stage,
    /** `onTrimMemory`: how short of memory Android is, or how far down the app is on its list. */
    private val onTrim: (level: Int) -> Unit,
) : BroadcastReceiver(), Application.ActivityLifecycleCallbacks, ComponentCallbacks2, AutoCloseable {
    private val app = context.applicationContext
    private val power = app.getSystemService(PowerManager::class.java)
    private var activity: Activity? = null

    init {
        (app as? Application)?.registerActivityLifecycleCallbacks(this)
        app.registerComponentCallbacks(this)
        // Nobody else can send these two, so it needs no word on who may.
        app.registerReceiver(this, IntentFilter(Intent.ACTION_SCREEN_OFF).apply { addAction(Intent.ACTION_SCREEN_ON) })
        lookAtScreen()
    }

    /** Flutter draws in [activity] now, which has started or is about to. */
    fun attach(activity: Activity) {
        this.activity = activity
        lookAtScreen()
        stage.attached()
    }

    /** The activity goes. Another one that [comesBack] takes its place at once. */
    fun detach(comesBack: Boolean) {
        activity = null
        stage.detached(comesBack)
    }

    override fun close() {
        activity = null
        (app as? Application)?.unregisterActivityLifecycleCallbacks(this)
        app.unregisterComponentCallbacks(this)
        app.unregisterReceiver(this)
    }

    /**
     * It says how it is by now: a broadcast may come late, and to an app that Android had frozen only after its
     * activity has started.
     */
    private fun lookAtScreen() = stage.screen(isLit = power.isInteractive)

    override fun onReceive(context: Context, intent: Intent) = lookAtScreen()

    override fun onActivityStarted(activity: Activity) {
        if (activity !== this.activity) return
        lookAtScreen()
        stage.started()
    }

    override fun onActivityStopped(activity: Activity) {
        if (activity !== this.activity) return
        // A small window stops when it is closed, and when the screen goes dark. It only grows without a stop.
        val isClosed = activity.isInPictureInPictureMode && power.isInteractive
        stage.stopped(isMadeAnew = activity.isChangingConfigurations, isClosed)
    }

    override fun onTrimMemory(level: Int) = onTrim(level)

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onLowMemory() = Unit

    override fun onConfigurationChanged(newConfig: Configuration) = Unit

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit

    override fun onActivityResumed(activity: Activity) = Unit

    override fun onActivityPaused(activity: Activity) = Unit

    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit

    override fun onActivityDestroyed(activity: Activity) = Unit
}
