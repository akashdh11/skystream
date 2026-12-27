/// The nodes of a CloudStream plugin's screen (plan 2K, Task 2K-8's fix
/// round; Ruling 2K-41, m3), written once for the device suites that look
/// through them for a node to act on: the CloudStream runtime suite
/// (`integration_test/cloudstream/cloudstream_runtime_test.dart`) and the
/// compatibility suite (`integration_test/compat/compat_test.dart`).
library;

import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamUiNode, CloudStreamUiSession;

/// Every node of [session]'s windows, the bottom window first, each tree in
/// order: a node, then its children's trees. None once the screen has
/// ended, since it then shows no window.
Iterable<CloudStreamUiNode> uiNodesOf(CloudStreamUiSession session) sync* {
  for (final window in session.windows) {
    yield* _under(window.root);
  }
}

/// [node], then every node of its children's trees, in order.
Iterable<CloudStreamUiNode> _under(CloudStreamUiNode node) sync* {
  yield node;
  for (final child in node.children) {
    yield* _under(child);
  }
}
