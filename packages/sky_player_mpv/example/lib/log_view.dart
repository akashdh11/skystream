import 'package:material_ui/material_ui.dart';

/// The log. It stands still while something in it is selected: a new line would
/// take the selection away.
class LogView extends StatefulWidget {
  const LogView(this.text, {super.key});
  final String text;

  @override
  State<LogView> createState() => _LogViewState();
}

class _LogViewState extends State<LogView> {
  final _focus = FocusNode();
  bool _isSelecting = false;
  late String _shown = widget.text;

  @override
  void initState() {
    super.initState();
    // The selection goes with the focus.
    _focus.addListener(() {
      if (!_focus.hasFocus) _select(false);
    });
  }

  @override
  void didUpdateWidget(LogView old) {
    super.didUpdateWidget(old);
    if (!_isSelecting) _shown = widget.text;
  }

  void _select(bool on) => setState(() {
    _isSelecting = on;
    if (!on) _shown = widget.text;
  });

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectableText(
    _shown,
    focusNode: _focus,
    style: const TextStyle(
      fontSize: 11,
      height: 1.4,
      fontFamily: 'Menlo',
      fontFamilyFallback: ['Consolas', 'DejaVu Sans Mono', 'monospace'],
    ),
    onSelectionChanged: (selection, _) {
      if (selection.isCollapsed == _isSelecting) {
        _select(!selection.isCollapsed);
      }
    },
  );
}
