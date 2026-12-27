// The watch party as a title's page knows it.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/playback/title_party.dart';

final class FakeParty implements TitleParty {
  @override
  bool isOn = false;

  final opened = <({SharedTitle? title, PlayerLaunch? launch})>[];

  @override
  Future<void> open(
    BuildContext context, {
    SharedTitle? title,
    PlayerLaunch? launch,
  }) async => opened.add((title: title, launch: launch));
}
