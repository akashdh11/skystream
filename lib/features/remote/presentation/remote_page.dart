import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/presentation/remote_device_page.dart';
import 'package:skystream/features/remote/presentation/remote_phone_page.dart';

/// "Phone remote" in Settings. A TV and a computer are steered, a phone and a
/// tablet steer. Settings gives it its frame.
class RemotePage extends ConsumerWidget {
  const RemotePage({super.key, required this.group});

  /// The name of the page's focus group.
  final String group;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(isSteeredProvider)
      ? RemoteDevicePage(group: group)
      : RemotePhonePage(group: group);
}
