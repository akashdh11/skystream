/// What a screen reader is told of what lies over the film and takes its keys: the
/// options panel, a dial or the menu.
typedef OverlayWords = ({
  /// What it is called, or its tab or its page that shows. Null where the button
  /// that opens it has said so.
  String? name,

  /// Whether [name] has a value in it that goes on while a key is held.
  bool runs,

  /// Whether the part that the keys have reached says [name] already.
  bool isNamed,

  /// What came of its list: what stands in the place of rows, say.
  String? news,

  /// The part that the keys have reached, and what that says. Null while the
  /// mouse is used.
  String? at,
  String? says,
});
