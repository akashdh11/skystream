import Foundation

/// What a track is called in a list.
public enum TrackLabel {
  /// Its own title, else the language as the viewer calls it, else "Track 3". `place` counts from 1 among the tracks of
  /// one type.
  public static func text(title: String?, language: String?, place: Int, in viewer: Locale = .current) -> String {
    if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty { return title }
    // Many languages write the names of languages small, but this one stands alone.
    if let tag = TrackLanguage(language)?.tag, let name = viewer.localizedString(forIdentifier: tag) {
      return name.prefix(1).uppercased(with: viewer) + name.dropFirst()
    }
    return "Track \(place)"
  }

  /// The title in AetherEngine's `TrackInfo.name`. Nil where the file has none, and the engine has made up a name out of
  /// the language or the number, and the codec. It says nowhere else which of the two it is.
  public static func title(_ name: String, id: Int, language: String?, codec: String) -> String? {
    let madeUp = "\(language?.uppercased() ?? "Track \(id)") (\(codec))"
    return name.isEmpty || name == madeUp ? nil : name
  }

  /// The name of the codec, as the other engines say it, where AetherEngine says that of FFmpeg's decoder.
  public static func codec(_ decoder: String) -> String {
    switch decoder {
    case "srt": "subrip"
    case "ssa": "ass"
    case "pgssub": "hdmv_pgs_subtitle"
    case "dvdsub": "dvd_subtitle"
    case "dvbsub": "dvb_subtitle"
    case "libzvbi_teletextdec": "dvb_teletext"
    case "dca": "dts"
    case "mp3float": "mp3"
    case "libopus": "opus"
    default: decoder
    }
  }
}

extension SkyTrack {
  /// A subtitle made of pictures: there is nothing in it to read.
  public var isPictures: Bool {
    ["hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle", "xsub"].contains(codec ?? "")
  }
}
