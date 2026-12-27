package dev.akash.skystream

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Another maker's player, started with exactly the fields of Dart's `AndroidIntentCall`
 * (lib/common/playback/external_call.dart): `package`, `address` and `extras`. Dart decides what
 * each player gets; here is only what takes Android.
 *
 * The address can be an extension's, so it opens nothing that only this app may read ([of]).
 */
object PlayerIntent {
    /**
     * Starts the player of [call]. Answers true when Android found it, false when it didn't, and
     * any other end with an error, which names only its kind: its text can hold the address.
     *
     * Android also finds no player when the app is there but takes no such address.
     */
    fun start(context: Context, call: MethodCall, result: MethodChannel.Result) {
        try {
            val intent = of(context, call) {
                FileProvider.getUriForFile(context, "${context.packageName}.fileProvider", it)
            }
            context.startActivity(intent)
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.success(false)
        } catch (e: Exception) {
            result.error("FAILED", e.javaClass.simpleName, null)
        }
    }

    /**
     * The intent of [call]: a view of its address as a video, by its package alone, with the right
     * to read the address. A file's path becomes the address that [addressOf] gives.
     *
     * It throws an [IllegalArgumentException] for a file that isn't there, and for one that is
     * private to this app, by its path or by the address of one of our own providers: with it the
     * player would get the right to read the file.
     */
    fun of(context: Context, call: MethodCall, addressOf: (File) -> Uri): Intent {
        val address = requireNotNull(call.argument<String>("address"))
        val data = if (address.startsWith("/")) {
            val file = File(address)
            // Canonical, since `/data/data` is a link and `..` leads around any prefix.
            require(file.exists() && !file.canonicalFile.startsWith(context.dataDir.canonicalFile))
            addressOf(file)
        } else {
            Uri.parse(address).also { require(!isOwn(it, context.packageName)) }
        }
        return Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(data, "video/*")
            setPackage(call.argument<String>("package"))
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            call.argument<Map<String, Any?>>("extras")?.forEach { (name, value) -> put(name, value) }
        }
    }

    /** Whether [data] is of a provider of this app. A user's number may stand before it: `0@…`. */
    private fun isOwn(data: Uri, packageName: String): Boolean {
        if (data.scheme != "content") return false
        val provider = data.authority.orEmpty().substringAfterLast('@')
        return provider == packageName || provider.startsWith("$packageName.")
    }

    /** Players ask for an extra by its type, and don't find a list where they look for an array. */
    private fun Intent.put(name: String, value: Any?) {
        when (value) {
            is String -> putExtra(name, value)
            is Int -> putExtra(name, value)
            is List<*> -> putExtra(name, value.map { it as String }.toTypedArray())
            is Map<*, *> -> putExtra(
                name,
                Bundle().apply { value.forEach { (key, text) -> putString(key as String, text as String) } },
            )
            else -> throw IllegalArgumentException(name)
        }
    }
}
