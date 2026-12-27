/// Layers with an effect over the picture.
library;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Where [root] and what is in it have a layer that fades, filters or masks.
///
/// On macOS and iOS the film is a platform view: such a layer over it is a
/// surface of that size, made anew each time it comes, and one over all of the
/// picture once made black frames. Android draws the film as a texture and never
/// showed it.
List<Rect> effectLayers(WidgetTester tester, Finder root) {
  final found = <Rect>[];
  void visit(RenderObject node) {
    // The framework keeps the last two to itself, so they go by their name.
    if (node is RenderAnimatedOpacity ||
        node is RenderOpacity ||
        node is RenderBackdropFilter ||
        node is RenderShaderMask ||
        const {
          '_ColorFilterRenderObject',
          '_ImageFilterRenderObject',
        }.contains(node.runtimeType.toString())) {
      found.add(
        MatrixUtils.transformRect(node.getTransformTo(null), node.paintBounds),
      );
    }
    node.visitChildren(visit);
  }

  visit(tester.renderObject(root));
  return found;
}

/// The route that [shown] is in, with whatever it comes in by. What is under it
/// is not its business: a page of the app may well fade.
Finder routeAround(Finder shown) => find
    .ancestor(
      of: shown,
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString().startsWith('_ModalScope<'),
        description: 'a route',
      ),
    )
    .first;
