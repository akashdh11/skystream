// Adapted from CloudStream (https://github.com/recloudstream/cloudstream), GPL-3.0.
package com.lagradost.cloudstream3.plugins

import android.content.Context
import com.fasterxml.jackson.annotation.JsonProperty
import dev.akash.cs3engine.host.HostHooks
import java.io.File
import java.util.concurrent.ConcurrentHashMap

data class PluginData(
    @JsonProperty("internalName") val internalName: String,
    @JsonProperty("url") val url: String?,
    @JsonProperty("isOnline") val isOnline: Boolean,
    @JsonProperty("filePath") val filePath: String,
    @JsonProperty("version") val version: Int,
)

/**
 * The part of CloudStream's plugin manager that plugins call: mostly to find their own file.
 * The engine owns loading, so requests to load or unload plugins are declined.
 */
object PluginManager {
    private class Entry(val data: PluginData, val plugin: BasePlugin, val order: Long)

    private val loaded = ConcurrentHashMap<String, Entry>()

    /**
     * Called by the engine as plugins come and go. [url] is where the plugin was downloaded from;
     * without one it counts as a local plugin, as a file the app was handed does upstream. [order] is
     * when its load began, among the engine's: a load given up on that finishes late never takes over
     * the entry of a later load of the same file (Ruling 2F-20).
     */
    fun onLoaded(file: File, internalName: String, version: Int, plugin: BasePlugin, url: String?, order: Long = Long.MAX_VALUE) {
        val entry = Entry(PluginData(internalName, url, url != null, file.absolutePath, version), plugin, order)
        loaded.merge(file.absolutePath, entry) { old, new -> if (old.order > new.order) old else new }
    }

    /** [plugin] went: its file's entry goes too, unless it's another load's of the file by now. */
    fun onUnloaded(file: File, plugin: BasePlugin) {
        loaded.computeIfPresent(file.absolutePath) { _, entry -> entry.takeUnless { it.plugin === plugin } }
    }

    val plugins: Map<String, BasePlugin> get() = loaded.mapValues { it.value.plugin }

    fun getPluginsOnline(): Array<PluginData> = loaded.values.map { it.data }.filter { it.isOnline }.toTypedArray()

    fun getPluginsLocal(): Array<PluginData> = loaded.values.map { it.data }.filterNot { it.isOnline }.toTypedArray()

    fun getPluginPath(context: Context, internalName: String, repositoryUrl: String): File =
        File(loaded.values.firstOrNull { it.data.internalName == internalName }?.data?.filePath ?: internalName)

    fun unloadPlugin(absolutePath: String) {
        HostHooks.log("a plugin asked to unload $absolutePath; the app decides that, so it stays loaded")
    }

    suspend fun loadSinglePlugin(context: Context, apiName: String): Boolean = false
}
