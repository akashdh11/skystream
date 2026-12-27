package dev.akash.skyplayer

import android.app.Activity
import android.app.Application
import android.app.PictureInPictureParams
import android.content.Intent
import android.os.Looper
import android.os.PowerManager
import androidx.test.core.app.ApplicationProvider
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ActivityController
import org.robolectric.util.ReflectionHelpers

/** What Android really says, and when. */
@RunWith(RobolectricTestRunner::class)
internal class AppSignsTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val power = shadowOf(app.getSystemService(PowerManager::class.java))
    private val said = mutableListOf<Any>()
    private val stage = Stage { said += if (it) "on" else "off" }
    private val signs = AppSigns(app, stage) { said += it }

    private var isClosed = false

    @After
    fun close() {
        if (!isClosed) signs.close()
        isClosed = true
    }

    private fun screen(isLit: Boolean, isTold: Boolean = true) {
        power.turnScreenOn(isLit)
        if (isTold) app.sendBroadcast(Intent(if (isLit) Intent.ACTION_SCREEN_ON else Intent.ACTION_SCREEN_OFF))
        shadowOf(Looper.getMainLooper()).idle()
    }

    /** As Flutter has it: the plugin hears of the activity while that is made. */
    private fun open(): ActivityController<Activity> {
        val activity = Robolectric.buildActivity(Activity::class.java).create()
        signs.attach(activity.get())
        return activity.start().resume()
    }

    @Test
    fun `Home and back`() {
        val activity = open()
        activity.pause()
        assertEquals(emptyList<Any>(), said)
        activity.stop()
        activity.restart().start().resume()
        assertEquals(listOf("off", "on"), said)
    }

    @Test
    fun `a small window may be closed, or go with the light`() {
        val activity = open()
        activity.get().enterPictureInPictureMode(PictureInPictureParams.Builder().build())
        activity.pause()
        assertEquals(emptyList<Any>(), said)
        power.turnScreenOn(false)
        activity.stop()
        assertEquals(listOf("off", false), said + stage.isOff)
        power.turnScreenOn(true)
        activity.restart().start().stop()
        assertEquals(listOf("off", "on", "off", true), said + stage.isOff)
    }

    @Test
    fun `a dark screen counts from the moment that Android tells of it`() {
        val activity = open()
        screen(isLit = false)
        assertEquals(listOf("off"), said)
        activity.pause().stop()
        screen(isLit = true)
        assertEquals(listOf("off"), said)
        activity.restart().start().resume()
        assertEquals(listOf("off", "on"), said)
    }

    @Test
    fun `word of the screen that comes late holds nobody up`() {
        val activity = open()
        screen(isLit = false)
        activity.pause().stop()
        // The app was frozen, and its activity starts before the broadcast has come.
        screen(isLit = true, isTold = false)
        activity.restart().start()
        assertEquals(listOf("off", "on"), said)
        app.sendBroadcast(Intent(Intent.ACTION_SCREEN_OFF))
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("off", "on"), said)
    }

    @Test
    fun `an activity that is made anew is no way out, and the old one says nothing more`() {
        val first = open()
        val old = first.get()
        ReflectionHelpers.setField(Activity::class.java, old, "mChangingConfigurations", true)
        first.pause().stop()
        signs.detach(comesBack = true)
        val next = open()
        assertEquals(emptyList<Any>(), said)
        signs.onActivityStopped(old)
        assertEquals(emptyList<Any>(), said)
        next.pause().stop()
        assertEquals(listOf("off"), said)
    }

    @Test
    fun `how short of memory Android is comes through, and nothing after the end`() {
        val activity = open()
        app.onTrimMemory(40)
        assertEquals(listOf<Any>(40), said)
        close()
        app.onTrimMemory(80)
        activity.pause().stop()
        screen(isLit = false)
        assertEquals(listOf<Any>(40), said)
    }
}
