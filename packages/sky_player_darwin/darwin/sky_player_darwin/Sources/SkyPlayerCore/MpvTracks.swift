import Foundation

/// What a film on mpv has to play, read from mpv's `track-list`, and the way back to mpv's own numbers.
struct MpvTracks: Equatable {
  /// A subtitle file beside the film. It is listed long before mpv has it.
  struct File: Equatable {
    /// The number in its id.
    var index: Int
    var subtitle: SkySubtitle
    /// What mpv was given for it.
    var url: URL?

    var id: String { TrackIds.sideCar(index) }
  }

  /// What is to play. `SkyTrack.offId` for none, nil: whatever plays.
  struct Choice: Equatable {
    var picture: String?
    var sound: String?
    var text: String?
    var second: String?
  }

  /// The pictures, the sounds and the subtitles, each in mpv's order, then the files.
  private(set) var all: [SkyTrack] = []
  /// Several qualities of one picture, so one of them is as good as another.
  private(set) var isLadder = false
  /// The film comes in many short files: DASH and HLS.
  private(set) var isInParts = false
  /// What stands in `vid`, `aid`, `sid` and `secondary-sid`.
  private(set) var playing: [String: String] = [:]
  /// The subtitle that shows beside the first one.
  private(set) var second: SkyTrack?
  /// The decoder of what plays.
  private(set) var decoders: [SkyTrackType: String] = [:]
  /// The entries of mpv's list behind each track. A sound that is inside each quality has one for each, and a file none
  /// until mpv has it.
  private var rows: [String: [Row]] = [:]

  /// `gammas`: those of the pictures that have played, by their `vid`. mpv knows them only from then on.
  init(_ list: MpvValue? = nil, gammas: [Int: String] = [:], files: [File] = []) {
    let entries = (list?.list ?? []).compactMap(Row.init)
    // A subtitle file may hold a film too. That one isn't for the viewer.
    let own = entries.filter { !$0.has("external") }
    let pictures = own.filter { $0.type == .video && !$0.has("albumart") }
    var sounds: [[Row]] = []
    for row in own where row.type == .audio {
      if let same = sounds.firstIndex(where: { row.isOnceMore($0) }) {
        sounds[same].append(row)
      } else {
        sounds.append([row])
      }
    }

    for row in pictures { add(Self.picture(row, gammas[row.id]), [row]) }
    let picture = pictures.first(where: \.isPlaying)
    for parts in sounds { add(Self.sound(parts, with: picture, among: pictures), parts) }
    for row in own where row.type == .text {
      add(Self.text(row, TrackIds.text(row.id), title: row.title, language: row.language), [row])
    }
    for file in files {
      let row = file.url.flatMap { url in entries.first { $0.type == .text && $0.isFile(url) } }
      let title = TrackTitle.named(file.subtitle.label)
      var track = Self.text(row, file.id, title: title, language: TrackTitle.language(file.subtitle.language))
      track.external = true
      add(track, row.map { [$0] } ?? [])
    }

    isInParts = own.contains { $0.number("hls-bitrate") != nil }
    isLadder = pictures.count > 1 && pictures.allSatisfy { $0.number("hls-bitrate") != nil }
    for (name, type) in [("vid", SkyTrackType.video), ("aid", .audio), ("sid", .text)] {
      let row = entries.first { $0.type == type && $0.isPlaying }
      playing[name] = row.map { "\($0.id)" } ?? "no"
      decoders[type] = row?.text("decoder")
    }
    let beside = entries.first(where: \.isSecond)
    playing["secondary-sid"] = beside.map { "\($0.id)" } ?? "no"
    second = beside.flatMap { row in all.first { rows[$0.id]?.contains(row) == true } }
  }

  private mutating func add(_ track: SkyTrack, _ itsRows: [Row]) {
    all.append(track)
    rows[track.id] = itsRows
  }

  func track(_ id: String?) -> SkyTrack? { all.first { $0.id == id } }

  /// Whether mpv can play it: it can't a file that it doesn't have.
  func isInMpv(_ id: String) -> Bool { rows[id]?.isEmpty == false }

  /// The name that mpv has for a track, for whoever reads `playing`.
  func id(of number: String, in name: String) -> String? {
    let type: SkyTrackType = name == "vid" ? .video : name == "aid" ? .audio : .text
    return all.first { $0.type == type && rows[$0.id]?.contains { "\($0.id)" == number } == true }?.id
  }

  /// What to set so that `choice` plays. What mpv has no track for is off.
  ///
  /// Where the sound is inside each quality, it goes along with the picture: with that of another quality mpv would load
  /// both.
  func numbers(for choice: Choice) -> [String: String] {
    var numbers: [String: String] = [:]
    func number(_ id: String?) -> String { id.flatMap { rows[$0]?.first }.map { "\($0.id)" } ?? "no" }
    if let picture = choice.picture { numbers["vid"] = number(picture) }
    if let sound = choice.sound {
      let picture = rows[choice.picture ?? id(of: playing["vid"] ?? "no", in: "vid") ?? ""]?.first
      numbers["aid"] = rows[sound].map { "\(Self.part(of: $0, for: picture).id)" } ?? "no"
    }
    if let text = choice.text { numbers["sid"] = number(text) }
    numbers["secondary-sid"] = number(choice.second)
    return numbers
  }

  // MARK: - in the contract's words

  /// What has no name gets none: the app finds words for it, in the viewer's language.
  private static func picture(_ row: Row, _ gamma: String?) -> SkyTrack {
    let height = row.number("demux-h")
    let bitrate = row.number("hls-bitrate") ?? row.number("demux-bitrate")
    let isDolbyVision = row.number("dolby-vision-profile") != nil
    return SkyTrack(
      type: .video, id: TrackIds.video(row.id),
      label: row.title ?? height.map { "\($0)p" } ?? bitrate.map { "\(($0 + 500) / 1000) kbps" } ?? row.language ?? "",
      language: row.language, codec: row.text("codec"), width: row.number("demux-w"), height: height,
      frameRate: row.fields["demux-fps"]?.number, bitrate: bitrate,
      hdr: isDolbyVision ? "dv" : gamma.flatMap { ["pq": "hdr10", "hlg": "hlg"][$0] },
      isDefault: row.has("default"),
      forced: row.has("forced"), commentary: row.has("commentary"), hearingImpaired: row.has("hearing-impaired"),
      selected: row.isPlaying)
  }

  private static func sound(_ parts: [Row], with picture: Row?, among pictures: [Row]) -> SkyTrack {
    let row = part(of: parts, for: picture)
    // What a playlist says of a quality is for its picture and its sound together.
    let bitrate = row.number("hls-bitrate")
    let isOfBoth = pictures.contains { $0.number("hls-bitrate") == bitrate }
    return SkyTrack(
      type: .audio, id: TrackIds.audio(parts[0].id), label: row.title ?? row.language ?? "", language: row.language,
      codec: row.text("codec"), bitrate: row.number("demux-bitrate") ?? (isOfBoth ? nil : bitrate),
      channels: row.number("demux-channel-count"), isDefault: row.has("default"), forced: row.has("forced"),
      commentary: row.has("commentary") || row.title.map(TrackTitle.isCommentary) == true,
      hearingImpaired: row.has("hearing-impaired"), selected: parts.contains(where: \.isPlaying))
  }

  private static func text(_ row: Row?, _ id: String, title: String?, language: String?) -> SkyTrack {
    func has(_ flag: String) -> Bool { row?.has(flag) == true }
    return SkyTrack(
      type: .text, id: id, label: title ?? language ?? "", language: language, codec: row?.text("codec"),
      isDefault: has("default"), forced: has("forced") || title.map(TrackTitle.isForced) == true,
      commentary: has("commentary") || title.map(TrackTitle.isCommentary) == true,
      hearingImpaired: has("hearing-impaired"), selected: row?.isPlaying == true)
  }

  /// The part of a sound that belongs to `picture`, else the one that plays, else its first.
  private static func part(of sound: [Row], for picture: Row?) -> Row {
    sound.first { picture?.sharesProgram(with: $0) == true } ?? sound.first(where: \.isPlaying) ?? sound[0]
  }
}

/// One entry of `track-list`. mpv leaves out what it doesn't know, a number that is zero too.
private struct Row: Equatable {
  let fields: MpvValue
  let id: Int
  let type: SkyTrackType

  init?(_ fields: MpvValue) {
    let types: [String: SkyTrackType] = ["video": .video, "audio": .audio, "sub": .text]
    guard let id = fields["id"]?.number.flatMap(Int.init(exactly:)), let type = types[fields["type"]?.text ?? ""]
    else { return nil }
    (self.fields, self.id, self.type) = (fields, id, type)
  }

  func has(_ flag: String) -> Bool { fields[flag]?.flag == true }
  func number(_ name: String) -> Int? { fields[name]?.number.flatMap(Int.init(exactly:)) }
  func text(_ name: String) -> String? { TrackTitle.named(fields[name]?.text) }
  var title: String? { text("title") }
  var language: String? { TrackTitle.language(fields["lang"]?.text) }

  /// Not the second subtitle, which mpv selects too.
  var isPlaying: Bool { has("selected") && number("main-selection") != 1 }
  var isSecond: Bool { has("selected") && number("main-selection") == 1 }

  /// On HLS the qualities it is in. DASH has a single program for all. Before 0.42 mpv says only the first one.
  private var programs: [MpvValue] { fields["program-ids"]?.list ?? fields["program-id"].map { [$0] } ?? [] }
  func sharesProgram(with other: Row) -> Bool { programs.contains(where: other.programs.contains) }

  /// Whether it is `sound` once more, for another quality: alike, and in none of its programs.
  func isOnceMore(_ sound: [Row]) -> Bool {
    let names = ["title", "lang", "commentary", "hearing-impaired", "visual-impaired"]
    return !programs.isEmpty
      && sound.allSatisfy { other in
        !sharesProgram(with: other) && names.allSatisfy { fields[$0] == other.fields[$0] }
      }
  }

  /// mpv spells a path its own way. All our files have a name of their own.
  func isFile(_ url: URL) -> Bool {
    text("external-filename").map { ($0 as NSString).lastPathComponent } == url.lastPathComponent
  }
}
