import Foundation

/// The seconds of processor time that [work] takes, on all threads. Unlike the clock on the wall it doesn't grow while
/// others keep the Mac busy, so a test can tell a walk over everything from a look at a few.
func cpuSeconds(_ work: () -> Void) -> Double {
  let start = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
  work()
  return Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - start) / 1e9
}
