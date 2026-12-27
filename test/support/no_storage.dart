import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:skystream/core/storage/storage_service.dart'
    show StorageService;

/// A storage that nobody asks, for a repository whose test answers for it.
/// Every member throws.
final class NoStorage extends Fake implements StorageService {}
