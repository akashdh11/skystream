import 'package:flutter/widgets.dart';
import 'package:skystream/app/desktop/app_binding.dart'
    show SystemAccessBinding;
import 'package:skystream/app/desktop/spoken_marks.dart' show SpokenMarks;

/// Says to the widgets below what [SystemAccessBinding] says to Flutter, and has
/// a screen reader told what the engine of a desktop leaves out ([SpokenMarks]).
///
/// It stands over the app from the first frame on, whatever is known by then:
/// put in later, it would move the whole app in the tree, and every state with
/// it would be gone. On a phone there is nothing to add, and there it is only
/// [child].
class SystemAccessScope extends StatelessWidget {
  const SystemAccessScope({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final binding = WidgetsBinding.instance;
    if (binding is! SystemAccessBinding) return child;
    return ValueListenableBuilder(
      valueListenable: binding.systemAccess,
      child: SpokenMarks(child: child),
      builder: (context, access, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            accessibleNavigation:
                media.accessibleNavigation || access.isReaderOn,
            disableAnimations:
                media.disableAnimations || access.wantsLessMotion,
          ),
          child: child!,
        );
      },
    );
  }
}
