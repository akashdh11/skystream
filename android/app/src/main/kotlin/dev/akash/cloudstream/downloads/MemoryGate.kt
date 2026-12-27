package dev.akash.skystream.downloads

/**
 * Whether the device has the memory for an engine without a screen while another app is in front
 * (plan 5C, R8). It decides about a start alone: an engine that runs is never stopped by it.
 */
object MemoryGate {
    /**
     * What has to be free above the line where Android begins to end processes
     * (`MemoryInfo.availMem` less `MemoryInfo.threshold`): 85 MB for the engine at the most, and 35
     * to spare. On 1 GB with a film in front it was 14 to 55 MB without swap, where the engine was
     * ended six times in an hour, and 161 or more with zram, where it never was.
     */
    const val ROOM = 120L * 1024 * 1024

    fun isOpen(available: Long, threshold: Long): Boolean = available - threshold >= ROOM
}
