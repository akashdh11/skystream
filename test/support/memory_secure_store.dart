// The secure store in memory, for the host tests (plan 3H, Task 3H-3a): the
// device suites' own, `integration_test/support/memory_secure_store.dart`,
// which the host tests reach through this file. It lives there, not in
// sky_test, which would need sky_data, and no dependency is added (M23).
export '../../integration_test/support/memory_secure_store.dart';
