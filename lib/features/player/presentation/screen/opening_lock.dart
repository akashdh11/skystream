import 'package:flutter/services.dart' show KeyDownEvent, KeyEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../common/device/device_facts_provider.dart';
import '../../application/player_ui_controller.dart';
import '../input/player_focus.dart';
import '../view_models/player_metrics.dart' show DeviceClass;
import '../view_models/player_shortcuts.dart';
import '../view_models/player_stops.dart' show WayIn;
import 'player_lock.dart';

/// [child], which is there for as long as there is no picture, behind the lock:
/// a screen that is locked stays so from one episode to the next. The lock over
/// the film itself goes and comes with the controls.
class OpeningLock extends StatefulWidget {
  const OpeningLock({
    super.key,
    required this.ui,
    required this.device,
    required this.inPip,
    required this.child,
  });

  final PlayerUiController ui;
  final DeviceClass device;

  /// Whether the app is Android's small window, where nothing can be pressed:
  /// the lock stays, and its chip is away.
  final bool inPip;
  final Widget child;

  @override
  State<OpeningLock> createState() => _OpeningLockState();
}

class _OpeningLockState extends State<OpeningLock> {
  /// Has the chip alone.
  final _focus = PlayerFocus();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// As over the film: a key brings the chip, and the focus to it. There is no
  /// film yet for the others.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = PlayerKey.flutter(event.logicalKey);
    if (key == null || event is! KeyDownEvent) return KeyEventResult.ignored;
    final answer = PlayerShortcuts.of(
      key,
      KeyPhase.down,
      KeyScene(remote: false, focus: _focus.at, locked: true),
    );
    if (answer.does != KeyDoes.show) return KeyEventResult.ignored;
    widget.ui.chrome.poke();
    _focus.enter(WayIn.tab);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.ui.locked,
    builder: (context, locked, child) => Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: locked,
          child: IgnorePointer(ignoring: locked, child: child),
        ),
        if (locked && !widget.inPip)
          Focus(
            focusNode: _focus.film,
            autofocus: true,
            onKeyEvent: _onKey,
            includeSemantics: false,
            child: Consumer(
              builder: (context, ref, _) => PlayerLock(
                device: widget.device,
                chrome: widget.ui.chrome,
                focus: _focus,
                onUnlock: widget.ui.clearLock,
                weak: ref.watch(
                  deviceFactsProvider.select((facts) => facts.isWeak),
                ),
              ),
            ),
          ),
      ],
    ),
    child: widget.child,
  );
}
