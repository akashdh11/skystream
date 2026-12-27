package dev.akash.skystream

import android.content.Context
import android.net.Network
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.InetAddress
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowNetwork

private const val TYPE = "_skystream-rc._tcp"

/** On Android 9 the app asks for one device after the other, from 14 on the system tells of changes by itself. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28, 36, 37])
class NearbyTest {
    private val context = RuntimeEnvironment.getApplication()
    private val nearby = Nearby(context)
    private val system by lazy { shadowOf(context.getSystemService(NsdManager::class.java)) }
    private val isOld = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE

    /** What Dart has heard: an answer, or the code of an error. */
    private val answers = mutableListOf<String?>()
    private val lists = mutableListOf<Any?>()

    private val result = object : MethodChannel.Result {
        override fun success(result: Any?) {
            answers += result as String?
        }

        override fun error(code: String, message: String?, details: Any?) {
            answers += code
        }

        override fun notImplemented() {
            answers += "not there"
        }
    }

    private val events = object : EventChannel.EventSink {
        override fun success(event: Any?) {
            lists += event
        }

        override fun error(code: String, message: String?, details: Any?) {
            lists += code
        }

        override fun endOfStream() = Unit
    }

    private fun service(name: String) = NsdServiceInfo().apply {
        serviceName = name
        serviceType = TYPE
    }

    private fun announce(name: String, port: Int = 4000) {
        val what = mapOf("type" to TYPE, "name" to name, "id" to "7f", "port" to port)
        nearby.onMethodCall(MethodCall("announce", what), result)
        idle()
    }

    private fun announced(name: String) =
        system.getRegistrationListener(service(name))?.let(system::getRegisteredServiceInfo)

    private fun idle(ms: Long = 0) = shadowOf(Looper.getMainLooper()).idleFor(ms, TimeUnit.MILLISECONDS)

    private val finds get() = system.getDiscoveryListeners(TYPE)!!.single()

    private fun find(name: String, on: Network? = null) {
        finds.onServiceFound(service(name).on(on))
        idle()
    }

    private fun lose(name: String, on: Network? = null) {
        finds.onServiceLost(service(name).on(on))
        idle()
    }

    private fun NsdServiceInfo.on(network: Network?) = apply { if (network != null) setNetwork(network) }

    /** The system knows where [name] is. */
    private fun isAt(name: String, vararg addresses: String, port: Int = 4000, id: String? = name, on: Int = 0) {
        val known = service(name).apply {
            this.port = port
            if (id != null) setAttribute("id", id)
            val all = addresses.map(InetAddress::getByName)
            if (isOld) {
                @Suppress("DEPRECATION")
                host = all.first()
            } else {
                hostAddresses = all
            }
        }
        if (isOld) system.getResolveListeners(service(name))!!.last().onServiceResolved(known)
        else system.getServiceInfoCallbacks(service(name))!![on].onServiceUpdated(known)
        idle()
    }

    private fun host(name: String, address: String, port: Int = 4000) =
        mapOf("id" to name, "name" to name, "address" to address, "port" to port)

    private val locks get() = shadowOf(context.getSystemService(WifiManager::class.java)).activeLockCount

    @Test fun aDeviceIsAnnouncedOnceAndTakenBack() {
        announce("Living room")
        assertEquals(listOf(null), answers)
        val said = announced("Living room")!!
        assertEquals(4000, said.port)
        assertEquals("7f", said.attributes["id"]!!.toString(Charsets.UTF_8))
        announce("Bedroom", port = 5000)
        assertNull("the second one takes the first one's place", announced("Living room"))
        assertEquals(5000, announced("Bedroom")!!.port)
        nearby.onMethodCall(MethodCall("withdraw", null), result)
        assertNull(announced("Bedroom"))
        nearby.onMethodCall(MethodCall("withdraw", null), result)
        assertEquals("nothing is there to take back", List(4) { null }, answers)
    }

    @Test fun whatCantBeAnnouncedSaysWhy() {
        announce("Living room")
        val said = system.getRegistrationListener(service("Living room"))!!
        said.onRegistrationFailed(service("Living room"), NsdManager.FAILURE_INTERNAL_ERROR)
        idle()
        assertEquals("an answer comes once", listOf(null), answers)
        assertEquals("and the Wi-Fi may rest", 0, locks)
        shadowOf(context).removeSystemService(Context.NSD_SERVICE)
        announce("Bedroom")
        assertEquals(listOf(null, "unavailable"), answers)
        assertEquals(0, locks)
    }

    @Test fun aNameIsCutBetweenTwoLetters() {
        assertEquals("Living room", Nearby.nameOf("Living room"))
        assertEquals("a".repeat(59), Nearby.nameOf("a".repeat(70)))
        // Three bytes for each sign of Kannada, and two of them make one letter here.
        assertEquals("ಕಿ".repeat(9), Nearby.nameOf("ಕಿ".repeat(20)))
        assertEquals("one letter that is too long, and no blank at the end", "a", Nearby.nameOf("a e" + "\u0301".repeat(40)))
    }

    @Test fun theWholeListComesAtEachChange() {
        nearby.onListen(TYPE, events)
        find("TV")
        assertEquals("nobody knows yet where it is", emptyList<Any>(), lists)
        isAt("TV", "192.168.1.7")
        assertEquals(listOf(host("TV", "192.168.1.7")), lists.last())
        find("Mac")
        isAt("Mac", "192.168.1.9", port = 5000)
        assertEquals(listOf(host("TV", "192.168.1.7"), host("Mac", "192.168.1.9", 5000)), lists.last())
        if (isOld) find("TV")
        isAt("TV", "192.168.1.8", port = 4001)
        assertEquals(listOf(host("TV", "192.168.1.8", 4001), host("Mac", "192.168.1.9", 5000)), lists.last())
        val before = lists.size
        if (isOld) find("TV")
        isAt("TV", "192.168.1.8", port = 4001)
        assertEquals("nothing has changed", before, lists.size)
        lose("TV")
        assertEquals(listOf(host("Mac", "192.168.1.9", 5000)), lists.last())
        lose("Mac")
        assertEquals(emptyList<Any>(), lists.last())
    }

    @Test fun whoDoesntSayWhoItIsStaysOut() {
        nearby.onListen(TYPE, events)
        find("Printer")
        isAt("Printer", "192.168.1.7", id = null)
        assertEquals(emptyList<Any>(), lists)
    }

    @Test @Config(sdk = [36, 37]) fun anAddressOfTheOldKindIsTheFirstChoice() {
        nearby.onListen(TYPE, events)
        find("TV")
        isAt("TV", "fe80::1", "2001:db8::7", "192.168.1.7")
        assertEquals(listOf(host("TV", "192.168.1.7")), lists.last())
        isAt("TV", "fe80::1", "2001:db8::7")
        assertEquals(listOf(host("TV", InetAddress.getByName("2001:db8::7").hostAddress!!)), lists.last())
    }

    @Test @Config(sdk = [36, 37]) fun whoIsOnTwoNetworksIsThereOnce() {
        val (cable, wifi) = ShadowNetwork.newInstance(1) to ShadowNetwork.newInstance(2)
        nearby.onListen(TYPE, events)
        find("TV", on = cable)
        find("TV", on = wifi)
        isAt("TV", "192.168.1.7", on = 0)
        isAt("TV", "192.168.1.8", on = 1)
        assertEquals(listOf<Any>(listOf(host("TV", "192.168.1.7"))), lists)
        lose("TV", on = cable)
        assertEquals("and still is without one of them", listOf(host("TV", "192.168.1.8")), lists.last())
    }

    @Test fun whoCantSearchSaysWhy() {
        for ((code, said) in listOf(7 to "denied", NsdManager.FAILURE_INTERNAL_ERROR to "unavailable")) {
            nearby.onListen(TYPE, events)
            finds.onStartDiscoveryFailed(TYPE, code)
            idle()
            assertEquals(said, lists.last())
            // As Dart does after an error.
            system.getDiscoveryListeners(TYPE)!!.toList().forEach { shadowlessStop(it) }
            nearby.onCancel(TYPE)
            assertEquals(0, locks)
        }
        shadowOf(context).removeSystemService(Context.NSD_SERVICE)
        nearby.onListen(TYPE, events)
        assertEquals("unavailable", lists.last())
    }

    /** The real one forgets whoever couldn't begin. */
    private fun shadowlessStop(listener: NsdManager.DiscoveryListener) =
        context.getSystemService(NsdManager::class.java).stopServiceDiscovery(listener)

    @Test fun nothingIsAskedOnceNobodyListens() {
        nearby.onListen(TYPE, events)
        val old = finds
        find("TV")
        nearby.onCancel(TYPE)
        assertTrue(system.getDiscoveryListeners(TYPE).orEmpty().isEmpty())
        if (!isOld) assertTrue(system.getServiceInfoCallbacks(service("TV")).orEmpty().isEmpty())
        old.onServiceFound(service("Mac"))
        idle(20_000)
        assertEquals(emptyList<Any>(), lists)
        assertTrue(system.getResolveListeners(service("Mac")).orEmpty().isEmpty())
        // Whoever has found nothing may look again.
        nearby.onListen(TYPE, events)
        find("TV")
        isAt("TV", "192.168.1.7")
        assertEquals(1, lists.size)
    }

    @Test fun theWifiListensAsLongAsSomebodyNeedsIt() {
        assertEquals("nothing is made before the first call", 0, locks)
        nearby.onListen(TYPE, events)
        announce("Phone")
        assertEquals(1, locks)
        nearby.onCancel(TYPE)
        assertEquals("the phone is still announced", 1, locks)
        nearby.end()
        assertEquals(0, locks)
        assertNull(announced("Phone"))
    }

    private fun askedFor(name: String) = system.getResolveListeners(service(name)).orEmpty().size

    @Test @Config(sdk = [28]) fun oneIsAskedForAfterTheOther() {
        nearby.onListen(TYPE, events)
        find("TV")
        find("Mac")
        assertEquals(listOf(1, 0), listOf(askedFor("TV"), askedFor("Mac")))
        isAt("TV", "192.168.1.7")
        assertEquals(listOf(1, 1), listOf(askedFor("TV"), askedFor("Mac")))
        // One that fails gets a second try, and no third.
        repeat(3) {
            system.getResolveListeners(service("Mac"))!!.last().onResolveFailed(service("Mac"), NsdManager.FAILURE_INTERNAL_ERROR)
            idle()
        }
        assertEquals(2, askedFor("Mac"))
        find("PC")
        isAt("PC", "192.168.1.5")
        assertEquals(listOf(host("TV", "192.168.1.7"), host("PC", "192.168.1.5")), lists.last())
    }

    /** The system says nothing where the same name comes back at once: seen on Android 12. */
    @Test @Config(sdk = [28]) fun whoWasFoundIsAskedAgainWhereItIs() {
        nearby.onListen(TYPE, events)
        find("TV")
        isAt("TV", "192.168.1.7")
        idle(4_000)
        assertEquals(1, askedFor("TV"))
        idle(1_000)
        assertEquals(2, askedFor("TV"))
        isAt("TV", "192.168.1.7", port = 4001)
        assertEquals(listOf(host("TV", "192.168.1.7", 4001)), lists.last())
        idle(5_000)
        assertEquals(3, askedFor("TV"))
        // It was switched off, and says nothing: that costs one question.
        idle(60_000)
        assertEquals(3, askedFor("TV"))
        find("TV")
        isAt("TV", "192.168.1.7", port = 4002)
        lose("TV")
        idle(60_000)
        assertEquals("nobody asks for who has gone", 4, askedFor("TV"))
    }

    @Test @Config(sdk = [28]) fun whoIsSwitchedOffHoldsUpNobodyElse() {
        nearby.onListen(TYPE, events)
        find("Old TV")
        find("TV")
        idle(4_000)
        assertEquals(0, askedFor("TV"))
        idle(1_500)
        assertEquals("it is asked for elsewhere", 1, askedFor("TV"))
        isAt("TV", "192.168.1.7")
        isAt("Old TV", "192.168.1.3")
        assertEquals("a late answer is one", 2, (lists.last() as List<*>).size)
        // The question of an older search still stands.
        find("Mac")
        system.getResolveListeners(service("Mac"))!!.last().onResolveFailed(service("Mac"), NsdManager.FAILURE_ALREADY_ACTIVE)
        idle()
        assertEquals(2, askedFor("Mac"))
    }

    @Test fun theChannelsAreTheOnesDartAsks() =
        assertEquals("skystream/nearby" to "skystream/nearby/hosts", Nearby.CALLS to Nearby.HOSTS)
}
