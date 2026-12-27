// joules PID…: for each process a line "PID ENERGY_NJ CPU_NS FOOTPRINT_BYTES WAKEUPS", all since it began.
// Needs no root for one's own processes. A process that is gone, or somebody else's, has no line. Those wake-ups that found
// the whole package asleep (ri_pkg_idle_wkups) are among WAKEUPS already.
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>

int main(int count, char **words) {
  mach_timebase_info_data_t base;
  mach_timebase_info(&base);
  for (int i = 1; i < count; i++) {
    struct rusage_info_v6 it;
    if (proc_pid_rusage(atoi(words[i]), RUSAGE_INFO_V6, (rusage_info_t *)&it) != 0) continue;
    printf("%s %llu %llu %llu %llu\n", words[i], it.ri_energy_nj,
           (it.ri_user_time + it.ri_system_time) * base.numer / base.denom, it.ri_phys_footprint,
           it.ri_interrupt_wkups);
  }
}
