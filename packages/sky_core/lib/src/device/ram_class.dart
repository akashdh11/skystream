/// How much memory a device has to work with, in the three steps the runtime
/// limits are set by (spec §7).
enum RamClass {
  /// 2,048 MB or less: the TV sticks and entry phones the app must stay
  /// smooth on.
  low,

  /// Above 2,048 MB, up to 4,096 MB.
  mid,

  /// Above 4,096 MB.
  high;

  /// The class of a device with [totalMb] of RAM.
  ///
  /// This reads the RAM alone. `DeviceFacts.ramClass` is the one that also
  /// obeys the OEM's low-RAM flag.
  static RamClass fromTotalMb(int totalMb) {
    if (totalMb <= 2048) return low;
    if (totalMb <= 4096) return mid;
    return high;
  }
}
