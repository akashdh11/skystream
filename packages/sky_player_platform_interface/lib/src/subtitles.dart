import 'package:meta/meta.dart';

import 'value_type.dart';

/// A subtitle file that is not inside the media.
@immutable
final class ExternalSubtitle with ValueType {
  const ExternalSubtitle({
    required this.uri,
    this.language,
    this.label,
    this.headers = const {},
    this.charset,
    this.mimeType,
  });

  final Uri uri;

  /// The language tag as the source gave it, for example `en` or `pt-BR`.
  final String? language;
  final String? label;

  /// Sent when the engine fetches [uri].
  final Map<String, String> headers;

  /// The text encoding, for example `windows-1256`. Null means detect it.
  final String? charset;

  /// For example `application/x-subrip`. Null means sniff it.
  final String? mimeType;

  @override
  List<Object?> get fields => [
    uri,
    language,
    label,
    headers,
    charset,
    mimeType,
  ];
}

/// Where the subtitle's file puts its text.
enum CuePlacement { bottom, middle, top }

/// A run of a [TextCue]'s text in one style. Line breaks are `\n`s in [text].
@immutable
final class CueSpan with ValueType {
  const CueSpan(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.textArgb,
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool underline;

  /// The colour the file gives this run. Null means the viewer's.
  final int? textArgb;

  @override
  List<Object?> get fields => [text, bold, italic, underline, textArgb];
}

/// A text subtitle to show now, for the app to draw.
@immutable
final class TextCue with ValueType {
  const TextCue(this.spans, {this.placement = CuePlacement.bottom});

  final List<CueSpan> spans;
  final CuePlacement placement;

  /// The text without its styling.
  String get text => spans.map((span) => span.text).join();

  @override
  List<Object?> get fields => [spans, placement];
}

/// The edge drawn around subtitle text. The names are CloudStream's edge types.
enum SubtitleEdge { none, outline, dropShadow, raised, depressed }

enum SubtitleAlignment { left, center, right }

/// What an ASS/SSA subtitle looks like: its own styling, or the viewer's.
enum AssRendering { fileStyle, appStyle }

/// How subtitles look. An engine applies the fields it lists in
/// `EngineCapabilities.subtitleStyleFields` and ignores the rest.
@immutable
final class SubtitleStyle with ValueType {
  const SubtitleStyle({
    this.fontFamily,
    this.fontScale = 1.0,
    this.bold = false,
    this.italic = false,
    this.textArgb = 0xFFFFFFFF,
    this.edge = SubtitleEdge.none,
    this.edgeArgb = 0xFF000000,
    this.edgeSize = 2.0,
    this.backgroundArgb = 0xBF000000,
    this.backgroundRadius = 0.0,
    this.windowArgb = 0x00000000,
    this.alignment,
    this.bottomOffsetFraction = 0.08,
    this.assRendering = AssRendering.fileStyle,
  });

  /// The name of a font family the system has, such as `serif`. Never a file's
  /// path. Null means the engine's default font.
  final String? fontFamily;

  /// 1.0 is the engine's normal size.
  final double fontScale;
  final bool bold;
  final bool italic;

  /// The alpha byte is the text's opacity.
  final int textArgb;
  final SubtitleEdge edge;
  final int edgeArgb;

  /// How thick the edge is, in logical pixels. An outline is a stroke of this
  /// width along the letter's own edge, so half of it lies under the letter.
  final double edgeSize;

  /// Alpha 0 means no box behind the text.
  final int backgroundArgb;

  /// In logical pixels.
  final double backgroundRadius;
  final int windowArgb;

  /// Null means the subtitle's own alignment.
  final SubtitleAlignment? alignment;

  /// The gap below the text, as a fraction of the video's height.
  final double bottomOffsetFraction;
  final AssRendering assRendering;

  SubtitleStyle copyWith({
    String? fontFamily,
    double? fontScale,
    bool? bold,
    bool? italic,
    int? textArgb,
    SubtitleEdge? edge,
    int? edgeArgb,
    double? edgeSize,
    int? backgroundArgb,
    double? backgroundRadius,
    int? windowArgb,
    SubtitleAlignment? alignment,
    double? bottomOffsetFraction,
    AssRendering? assRendering,
  }) => SubtitleStyle(
    fontFamily: fontFamily ?? this.fontFamily,
    fontScale: fontScale ?? this.fontScale,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    textArgb: textArgb ?? this.textArgb,
    edge: edge ?? this.edge,
    edgeArgb: edgeArgb ?? this.edgeArgb,
    edgeSize: edgeSize ?? this.edgeSize,
    backgroundArgb: backgroundArgb ?? this.backgroundArgb,
    backgroundRadius: backgroundRadius ?? this.backgroundRadius,
    windowArgb: windowArgb ?? this.windowArgb,
    alignment: alignment ?? this.alignment,
    bottomOffsetFraction: bottomOffsetFraction ?? this.bottomOffsetFraction,
    assRendering: assRendering ?? this.assRendering,
  );

  @override
  List<Object?> get fields => [
    fontFamily,
    fontScale,
    bold,
    italic,
    textArgb,
    edge,
    edgeArgb,
    edgeSize,
    backgroundArgb,
    backgroundRadius,
    windowArgb,
    alignment,
    bottomOffsetFraction,
    assRendering,
  ];
}
