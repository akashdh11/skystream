package dev.akash.skyplayer.errors

import android.content.Context
import android.net.ConnectivityManager
import android.net.ConnectivityManager.NetworkCallback
import android.net.LinkProperties
import android.net.Network
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowConnectivityManager
import org.robolectric.shadows.ShadowNetwork
import org.robolectric.shadows.ShadowNetworkCapabilities

@RunWith(RobolectricTestRunner::class)
internal class ConnectivityTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val android = shadowOf(context.getSystemService(ConnectivityManager::class.java))
    private val wifi = ShadowNetwork.newInstance(1)
    private val mobile = ShadowNetwork.newInstance(2)
    /** What it said, in order: whether there is a network, or that it is another one. */
    private val said = mutableListOf<Any>()
    private val told get() = said.filterIsInstance<Boolean>()
    private val others get() = said.count { it == OTHER }

    private fun listen(level: Int = 36) = Connectivity(context, level, { said += OTHER }) { said += it }

    private fun say(what: NetworkCallback.() -> Unit) = android.networkCallbacks.toList().forEach(what)

    @Test
    fun `without a network it says so at once, and with one nothing`() {
        listen().close()
        assertEquals(emptyList<Boolean>(), told)
        android.setActiveNetworkInfo(null)
        listen()
        assertEquals(listOf(false), told)
        say { onBlockedStatusChanged(wifi, false) }
        assertEquals(listOf(false, true), told)
    }

    @Test
    fun `it goes and comes, and each is told once`() {
        listen()
        say { onBlockedStatusChanged(wifi, false) }
        say { onLost(wifi) }
        say { onLost(wifi) }
        say { onAvailable(mobile) }
        assertEquals("not known yet whether we may use it", listOf(false), told)
        say { onBlockedStatusChanged(mobile, false) }
        assertEquals(listOf(false, true), told)
    }

    @Test
    fun `one that we may not use is none`() {
        listen()
        say { onBlockedStatusChanged(wifi, true) }
        say { onBlockedStatusChanged(wifi, false) }
        assertEquals(listOf(false, true), told)
    }

    @Test
    fun `when another has taken over already, the end of the old one is nothing`() {
        listen()
        say { onBlockedStatusChanged(wifi, false) }
        say { onBlockedStatusChanged(mobile, false) }
        say { onLost(wifi) }
        assertEquals(emptyList<Boolean>(), told)
        say { onLost(mobile) }
        assertEquals(listOf(false), told)
    }

    @Test
    fun `before Android 10 one that is there may be used`() {
        listen(level = 28)
        say { onLost(wifi) }
        say { onAvailable(mobile) }
        assertEquals(listOf(false, true), told)
    }

    @Test
    fun `the first network is no other, nor is one that says more of itself, or that we may use again`() {
        listen()
        repeat(2) { say { onBlockedStatusChanged(wifi, false) } }
        say { onCapabilitiesChanged(wifi, ShadowNetworkCapabilities.newInstance()) }
        say { onLinkPropertiesChanged(wifi, LinkProperties()) }
        say { onBlockedStatusChanged(wifi, true) }
        say { onBlockedStatusChanged(wifi, false) }
        assertEquals(listOf<Any>(false, true), said)
    }

    @Test
    fun `nor is the first one where there was none`() {
        android.setActiveNetworkInfo(null)
        listen()
        say { onBlockedStatusChanged(wifi, false) }
        assertEquals(listOf<Any>(false, true), said)
    }

    @Test
    fun `another one is told at once, while there is a network all the time`() {
        for (level in listOf(28, 36)) {
            said.clear()
            val connectivity = listen(level)
            fun comes(network: Network) = say {
                onAvailable(network)
                if (level > 28) onBlockedStatusChanged(network, false)
            }
            comes(wifi)
            comes(mobile)
            assertEquals("from Wi-Fi to mobile data on $level", listOf<Any>(OTHER), said)
            say { onLost(wifi) }
            comes(wifi)
            assertEquals("and back on $level", listOf<Any>(OTHER, OTHER), said)
            connectivity.close()
        }
    }

    @Test
    fun `after a break it is another one in any case, and that is told before there is a network again`() {
        listen()
        say { onBlockedStatusChanged(wifi, false) }
        for (next in listOf(wifi, mobile)) {
            said.clear()
            say { onLost(wifi) }
            say { onLost(mobile) }
            say { onBlockedStatusChanged(next, false) }
            assertEquals(listOf(false, OTHER, true), said)
        }
    }

    @Test
    fun `one that we may not use is no other before we may`() {
        listen()
        say { onBlockedStatusChanged(wifi, false) }
        say { onLost(wifi) }
        say { onBlockedStatusChanged(mobile, true) }
        assertEquals(0, others)
        say { onBlockedStatusChanged(mobile, false) }
        assertEquals(listOf(false, OTHER, true), said)
    }

    @Test
    fun `after its end it doesn't listen, and tells nothing that was on its way`() {
        val connectivity = listen()
        val callbacks = android.networkCallbacks.toList()
        assertEquals(1, callbacks.size)
        connectivity.close()
        assertEquals(0, android.networkCallbacks.size)
        callbacks.forEach { it.onLost(wifi) }
        callbacks.forEach { it.onBlockedStatusChanged(mobile, false) }
        assertEquals(emptyList<Any>(), said)
    }

    @Test
    @Config(shadows = [Refuses::class])
    fun `where Android doesn't let us listen there is a network`() {
        android.setActiveNetworkInfo(null)
        listen().close()
        assertEquals(emptyList<Boolean>(), told)
    }

    @Implements(ConnectivityManager::class)
    class Refuses : ShadowConnectivityManager() {
        @Implementation
        override fun registerDefaultNetworkCallback(networkCallback: NetworkCallback): Unit =
            throw SecurityException("Package android does not belong to 10123")
    }

    private companion object {
        const val OTHER = "another network"
    }
}
