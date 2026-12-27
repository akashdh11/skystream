// The nodes of a CloudStream plugin's screen (plan 2K, Task 2K-8's fix round;
// Ruling 2K-41, m3: integration_test/support/cloudstream_ui_nodes.dart),
// written once for the two device suites that look through them for a node
// to act on: the CloudStream runtime suite and the compatibility suite.
//
// Pure Dart: a test session's windows, with no engine.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamUiApi,
        CloudStreamUiKind,
        CloudStreamUiNode,
        CloudStreamUiSession,
        CloudStreamUiWindow;

import '../../integration_test/support/cloudstream_ui_nodes.dart';

/// A screen's engine that nothing here asks.
final class _NoEngine implements CloudStreamUiApi {
  @override
  Future<void> uiAction(
    int session,
    int node,
    String action,
    Object? value,
  ) async {}

  @override
  Future<void> closeUi(int session, {required bool force}) async {}
}

void main() {
  test("every node of a screen's windows, the bottom window first, each tree "
      'in order, and none once the screen has ended', () {
    final session = CloudStreamUiSession.test(
      _NoEngine(),
      windows: const [
        // The fixture's "Pick a server", as the engine sends it.
        CloudStreamUiWindow(
          id: 'w1',
          kind: 'dialog',
          root: CloudStreamUiNode(
            id: 1,
            kind: CloudStreamUiKind.column,
            children: [
              CloudStreamUiNode(
                id: 2,
                kind: CloudStreamUiKind.text,
                text: 'Pick a server',
              ),
              CloudStreamUiNode(
                id: 3,
                kind: CloudStreamUiKind.row,
                children: [
                  CloudStreamUiNode(
                    id: 4,
                    kind: CloudStreamUiKind.button,
                    text: 'Server 1',
                  ),
                  CloudStreamUiNode(
                    id: 5,
                    kind: CloudStreamUiKind.button,
                    text: 'Server 2',
                  ),
                ],
              ),
            ],
          ),
        ),
        // A window over it.
        CloudStreamUiWindow(
          id: 'w2',
          kind: 'sheet',
          root: CloudStreamUiNode(
            id: 6,
            kind: CloudStreamUiKind.button,
            text: 'OK',
          ),
        ),
      ],
    );
    addTearDown(session.dispose);

    expect(
      [for (final node in uiNodesOf(session)) node.id],
      [1, 2, 3, 4, 5, 6],
    );

    session.receive({
      'event': 'uiClosed',
      'session': session.id,
      'reason': 'closed',
    });
    expect(uiNodesOf(session), isEmpty, reason: 'an ended screen shows none');
  });
}
