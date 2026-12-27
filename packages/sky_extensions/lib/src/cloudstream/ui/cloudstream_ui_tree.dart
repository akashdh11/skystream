/// A CloudStream plugin's windows as the engine describes them in its `ui`
/// events (plan 2F-9; facts-engine §4.6): what each view means, for the app to
/// draw with its own widgets and theme. v2's `ui_tree.dart`, renamed, with
/// the same fields and parsing.
library;

import 'package:meta/meta.dart';

/// What a view is, in the engine's classifier's terms.
enum CloudStreamUiKind {
  column,
  row,
  text,
  button,
  iconButton,
  checkbox,
  switchToggle,
  radio,
  field,
  dropdown,
  slider,
  progress,
  image,
  list,
  page,
  other,
}

/// The kind the engine's [name] for it says: `switch` is [switchToggle], and
/// a name it doesn't know is [CloudStreamUiKind.other].
CloudStreamUiKind _kind(Object? name) => switch (name) {
  'column' => CloudStreamUiKind.column,
  'row' => CloudStreamUiKind.row,
  'text' => CloudStreamUiKind.text,
  'button' => CloudStreamUiKind.button,
  'iconButton' => CloudStreamUiKind.iconButton,
  'checkbox' => CloudStreamUiKind.checkbox,
  'switch' => CloudStreamUiKind.switchToggle,
  'radio' => CloudStreamUiKind.radio,
  'field' => CloudStreamUiKind.field,
  'dropdown' => CloudStreamUiKind.dropdown,
  'slider' => CloudStreamUiKind.slider,
  'progress' => CloudStreamUiKind.progress,
  'image' => CloudStreamUiKind.image,
  'list' => CloudStreamUiKind.list,
  'page' => CloudStreamUiKind.page,
  _ => CloudStreamUiKind.other,
};

/// One view of a plugin's window. Its texts are the plugin's own: shown,
/// never logged.
@immutable
final class CloudStreamUiNode {
  const CloudStreamUiNode({
    required this.id,
    required this.kind,
    this.text,
    this.hint,
    this.label,
    this.heading = false,
    this.checked = false,
    this.enabled = true,
    this.tappable = false,
    this.input = 'text',
    this.options = const [],
    this.selected,
    this.value,
    this.max,
    this.items,
    this.icon,
    this.weight,
    this.children = const [],
  });

  /// The view as the engine sends it. What the engine leaves out reads as its
  /// default, and a child that isn't a map is left out.
  factory CloudStreamUiNode.fromJson(Map<String, dynamic> json) =>
      CloudStreamUiNode(
        id: (json['id'] as num).toInt(),
        kind: _kind(json['kind']),
        text: json['text'] as String?,
        hint: json['hint'] as String?,
        label: json['label'] as String?,
        heading: json['heading'] == true,
        checked: json['checked'] == true,
        enabled: json['enabled'] != false,
        tappable: json['tappable'] == true,
        input: json['input'] as String? ?? 'text',
        options: [
          for (final option in (json['options'] as List?) ?? const [])
            '$option',
        ],
        selected: (json['selected'] as num?)?.toInt(),
        value: json['value'] as num?,
        max: json['max'] as num?,
        items: (json['items'] as num?)?.toInt(),
        icon: json['icon'] as String?,
        weight: (json['weight'] as num?)?.toDouble(),
        children: [
          for (final child in (json['children'] as List?) ?? const [])
            if (child is Map)
              CloudStreamUiNode.fromJson(Map<String, dynamic>.from(child)),
        ],
      );

  /// The engine's number for the view, stable while it lives: actions name
  /// it.
  final int id;
  final CloudStreamUiKind kind;
  final String? text;
  final String? hint;

  /// The view's content description.
  final String? label;

  /// Whether its text is a heading: 18 sp or more, or bold.
  final bool heading;
  final bool checked;
  final bool enabled;
  final bool tappable;

  /// For fields: `text`, `number`, `password`, `email`, `url` or `multiline`.
  final String input;

  /// A dropdown's options (at most 200), and the one [selected].
  final List<String> options;
  final int? selected;

  /// A slider's or a determinate progress bar's value, out of [max].
  final num? value;
  final num? max;

  /// For lists: how many items it has. [children] are the items.
  final int? items;
  final String? icon;
  final double? weight;
  final List<CloudStreamUiNode> children;

  /// A checkbox, a switch or a radio button.
  bool get isToggle =>
      kind == CloudStreamUiKind.checkbox ||
      kind == CloudStreamUiKind.switchToggle ||
      kind == CloudStreamUiKind.radio;

  /// A column, a row or a list.
  bool get isContainer =>
      kind == CloudStreamUiKind.column ||
      kind == CloudStreamUiKind.row ||
      kind == CloudStreamUiKind.list;

  /// Its text, or else its content description; null when it has neither.
  String? get words {
    final own = text?.trim() ?? '';
    if (own.isNotEmpty) return own;
    final described = label?.trim() ?? '';
    return described.isEmpty ? null : described;
  }
}

/// One window a plugin shows: a sheet, a dialog, an alert, a page or a popup.
@immutable
final class CloudStreamUiWindow {
  const CloudStreamUiWindow({
    required this.id,
    required this.kind,
    required this.root,
    this.title,
    this.cancelable = true,
    this.hidden,
    this.fullScreen = false,
    this.keepScreenOn = false,
    this.orientation,
    this.takesBack = false,
    this.stepsBack = 0,
  });

  /// The window as the engine sends it: its id (`w1`, `w2`, ...), kind,
  /// cancelable, root, and when they say something, title, hidden,
  /// fullScreen, keepScreenOn, orientation, takesBack and stepsBack. A kind it
  /// leaves out reads as `dialog`.
  factory CloudStreamUiWindow.fromJson(Map<String, dynamic> json) =>
      CloudStreamUiWindow(
        id: json['id'] as String,
        kind: json['kind'] as String? ?? 'dialog',
        title: json['title'] as String?,
        cancelable: json['cancelable'] != false,
        hidden: json['hidden'] as bool?,
        fullScreen: json['fullScreen'] == true,
        keepScreenOn: json['keepScreenOn'] == true,
        orientation: (json['orientation'] as num?)?.toInt(),
        takesBack: json['takesBack'] == true,
        stepsBack: (json['stepsBack'] as num?)?.toInt() ?? 0,
        root: CloudStreamUiNode.fromJson(
          Map<String, dynamic>.from(json['root'] as Map),
        ),
      );

  final String id;

  /// `popup`, `sheet`, `alert` or `dialog`, as the engine names it.
  final String kind;

  /// Never sent today: a window's title is a node in its tree.
  final String? title;

  /// Whether Back, or the sheet's close button, may close it.
  final bool cancelable;

  /// On Android, whether the plugin's own window is kept invisible and
  /// untouchable, as it must be.
  final bool? hidden;

  /// Whether it asks for the whole screen.
  final bool fullScreen;

  /// Whether it asks that the screen stay on.
  final bool keepScreenOn;

  /// The orientation its plugin asked for, as Android's
  /// `SCREEN_ORIENTATION_*` (the JVM engines, on a full-screen window).
  final int? orientation;

  /// Whether Back goes to its page now, which may go a step back by it: a page
  /// inside the page is open, or its dialog has a key listener, which hears Back
  /// first. Back closes the window only once the page leaves it alone.
  final bool takesBack;

  /// How many Backs took a page of it a step back: to the page before, or in a
  /// web page's own history.
  final int stepsBack;
  final CloudStreamUiNode root;
}
