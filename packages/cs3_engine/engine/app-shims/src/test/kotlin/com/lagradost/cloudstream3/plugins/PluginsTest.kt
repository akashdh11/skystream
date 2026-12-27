package com.lagradost.cloudstream3.plugins

import com.lagradost.cloudstream3.actions.VideoClickAction
import com.lagradost.cloudstream3.extractors.Chillx
import com.lagradost.cloudstream3.utils.ExtractorApi
import com.lagradost.cloudstream3.utils.ExtractorLink
import kotlinx.coroutines.runBlocking
import java.io.File
import java.lang.reflect.Modifier
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

class PluginsTest {
    private class TestPlugin : Plugin()

    @Test
    fun `Plugin has the mark that extensions built with Compose read of it`() {
        // As CloudStream's app has it: a field of the class itself. An extension that asks for it and finds none doesn't load.
        val stable = Plugin::class.java.getField("\$stable")
        assertTrue(Modifier.isStatic(stable.modifiers))
        assertEquals(8, stable.getInt(null))
    }

    @Test
    fun `a plugin finds the address it was installed from`() {
        // An extension may register nothing unless it was installed from its own repository.
        val file = File("/plugins/installed-${System.nanoTime()}.cs3")
        val url = "https://repo.test/builds/ExampleProvider.cs3"
        val plugin = TestPlugin()
        PluginManager.onLoaded(file, "ExampleProvider", 35, plugin, url)
        try {
            val data = PluginManager.getPluginsOnline().single { it.filePath == file.absolutePath }
            assertEquals(url, data.url)
            assertTrue(data.isOnline)
            assertTrue(PluginManager.getPluginsLocal().none { it.filePath == file.absolutePath })
        } finally {
            PluginManager.onUnloaded(file, plugin)
        }
    }

    @Test
    fun `a plugin loaded from a file of unknown origin is a local one`() {
        val file = File("/plugins/local-${System.nanoTime()}.cs3")
        val plugin = TestPlugin()
        PluginManager.onLoaded(file, "Local", 1, plugin, null)
        try {
            val data = PluginManager.getPluginsLocal().single { it.filePath == file.absolutePath }
            assertNull(data.url)
            assertTrue(PluginManager.getPluginsOnline().none { it.filePath == file.absolutePath })
        } finally {
            PluginManager.onUnloaded(file, plugin)
        }
    }

    @Test
    fun `a load that began earlier and finished late neither takes over nor removes a later load's entry`() {
        // The engine gave up on the earlier load (Ruling 2F-20); the later one of the same file is the plugin now.
        val file = File("/plugins/twice-${System.nanoTime()}.cs3")
        val later = TestPlugin()
        val earlier = TestPlugin()
        PluginManager.onLoaded(file, "Twice", 2, later, null, order = 2)
        PluginManager.onLoaded(file, "Twice", 1, earlier, null, order = 1)
        assertSame(later, PluginManager.plugins[file.absolutePath])
        PluginManager.onUnloaded(file, earlier)
        assertSame(later, PluginManager.plugins[file.absolutePath])
        PluginManager.onUnloaded(file, later)
        assertNull(PluginManager.plugins[file.absolutePath])
    }

    @Test
    fun `a video click action a plugin registers is marked as the plugin's`() {
        val plugin = TestPlugin().apply { filename = "/plugins/streamorchard.cs3" }
        val action = object : VideoClickAction() {}
        plugin.registerVideoClickAction(action)
        assertEquals("/plugins/streamorchard.cs3", action.sourcePlugin)
    }

    @Test
    fun `Chillx, gone from CloudStream's library, is still an extractor to register and extend`() = runBlocking {
        val chillx: ExtractorApi = Chillx()
        assertEquals("Chillx", chillx.name)
        assertEquals("https://chillx.top", chillx.mainUrl)
        assertTrue(chillx.requiresReferer)
        // FBrook's own host keeps Chillx's code and changes only the site.
        val mela = object : Chillx() {
            override val name = "Vela"
            override val mainUrl = "https://player.example"
        }
        assertEquals("https://player.example", mela.mainUrl)
        val links = mutableListOf<ExtractorLink>()
        chillx.getUrl("https://chillx.top/v/1", null, {}, { links += it })
        assertTrue(links.isEmpty())
    }
}
