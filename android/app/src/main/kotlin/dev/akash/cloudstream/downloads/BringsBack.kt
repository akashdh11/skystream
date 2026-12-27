package dev.akash.skystream.downloads

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager

/**
 * Hears of a restart of the device and of an update of the app below Android 14, and of our own
 * alarm below 12 ([DownloadHosts]). The manifest has it off, and it is on only while something is to
 * go on: so a box with nothing to load starts nothing. Android itself keeps that switch, also over a
 * restart.
 */
class BringsBack : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) =
        AndroidSystem.of(context).keeper.broughtBack()

    companion object {
        /** Has [back] bring the work back, and nothing that was planned before. */
        fun plan(app: Context, back: Back) {
            // First: an alarm can't reach a receiver that is off.
            turn(app, isOn = back != Back.Never)
            val alarms = app.getSystemService(AlarmManager::class.java)
            if (back !is Back.At || !DownloadHosts.hasAlarm) {
                alarm(app, PendingIntent.FLAG_NO_CREATE)?.let {
                    alarms.cancel(it)
                    it.cancel()
                }
                return
            }
            // It needs no permission, since it isn't exact, and it comes while the device sleeps too,
            // if up to a quarter of an hour late.
            alarms.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                back.at,
                alarm(app, PendingIntent.FLAG_UPDATE_CURRENT)!!,
            )
        }

        private fun alarm(app: Context, flag: Int): PendingIntent? = PendingIntent.getBroadcast(
            app, 0, Intent(app, BringsBack::class.java), flag or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun turn(app: Context, isOn: Boolean) {
            val name = ComponentName(app, BringsBack::class.java)
            val now = if (isOn) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
            if (app.packageManager.getComponentEnabledSetting(name) == now) return
            app.packageManager.setComponentEnabledSetting(name, now, PackageManager.DONT_KILL_APP)
        }
    }
}
