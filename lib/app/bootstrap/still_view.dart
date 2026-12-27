import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;

/// The app's empty ground, where nothing can be said yet: while it isn't known
/// who is there, and while one person's pages go and another's come. It is over in
/// a moment, so it says nothing.
class StillView extends StatelessWidget {
  const StillView({super.key});

  @override
  Widget build(BuildContext context) =>
      SizedBox.expand(child: ColoredBox(color: context.nf.colors.base));
}
