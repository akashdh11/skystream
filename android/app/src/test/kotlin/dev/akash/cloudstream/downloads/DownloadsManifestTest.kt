package dev.akash.skystream.downloads

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Test
import org.w3c.dom.Element

private const val ANDROID = "http://schemas.android.com/apk/res/android"

/** What the system may call, and nobody else. A test on the JVM doesn't see the merged manifest. */
class DownloadsManifestTest {
    private val manifest = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        .newDocumentBuilder()
        .parse(
            generateSequence(File("").absoluteFile) { it.parentFile }
                .map { File(it, "android/app/src/main/AndroidManifest.xml") }
                .first(File::exists)
        ).documentElement

    private fun all(tag: String, inside: Element = manifest) =
        inside.getElementsByTagName(tag).let { found -> List(found.length) { found.item(it) as Element } }

    private fun Element.says(name: String) = getAttributeNS(ANDROID, name)

    private fun part(tag: String, name: String) =
        all(tag).single { it.says("name") == ".downloads.$name" }

    @Test fun nobodyButTheSystemMayCallAnyOfThem() {
        val ours = listOf("activity", "service", "receiver", "provider").flatMap { all(it) }
            .filter { it.says("name").startsWith(".downloads.") }
        assertEquals(
            listOf("TransferService", "TransferJob", "PausePressed", "BringsBack").map { ".downloads.$it" to "false" },
            ours.map { it.says("name") to it.says("exported") },
        )
    }

    @Test fun eachSaysWhatAndroidWantsOfIt() {
        assertEquals("dataSync", part("service", "TransferService").says("foregroundServiceType"))
        assertEquals("android.permission.BIND_JOB_SERVICE", part("service", "TransferJob").says("permission"))
        val receiver = part("receiver", "BringsBack")
        assertEquals("Only what has work turns it on.", "false", receiver.says("enabled"))
        assertEquals(
            setOf("android.intent.action.BOOT_COMPLETED", "android.intent.action.MY_PACKAGE_REPLACED"),
            all("action", receiver).map { it.says("name") }.toSet(),
        )
    }

    /** A job that comes back after a restart needs one of them, and an app without one crashes. */
    @Test fun thePermissionsAreThere() {
        val permissions = all("uses-permission").map { it.says("name").substringAfterLast('.') }
        assertEquals(
            emptySet<String>(),
            setOf(
                "ACCESS_NETWORK_STATE", "FOREGROUND_SERVICE", "FOREGROUND_SERVICE_DATA_SYNC",
                "RECEIVE_BOOT_COMPLETED", "RUN_USER_INITIATED_JOBS", "WAKE_LOCK",
            ) - permissions.toSet(),
        )
    }
}
