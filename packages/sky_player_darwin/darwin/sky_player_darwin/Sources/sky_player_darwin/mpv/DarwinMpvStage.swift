import AVFoundation
import SkyPlayerCore
import VideoToolbox

/// mpv's screen, and the sound session that a film on it needs.
@MainActor
final class DarwinMpvStage: MpvStage {
  private let view = SampleLayerView()
  private weak var container: PlayerContainerView?
  private var settings = SkySettings()
  private let pictures = PictureCount()
  private let card = SystemCard()
  private lazy var pip = MpvPip(view)
  var onPress: (@MainActor (SkyPress) -> Void)?
  var onPip: (@MainActor (Bool) -> Void)?

  init() {
    card.onPress = { [weak self] in self?.onPress?($0) }
    pip.onPress = { [weak self] in self?.onPress?($0) }
    pip.onChange = { [weak self] in self?.onPip?($0) }
  }

  /// What mpv gets at its start beside `MpvOptions.standing`.
  var options: [(name: String, value: String)] {
    let layer = Unmanaged.passUnretained(view.display).toOpaque()
    var options = [
      ("vo", "avfoundation"), ("wid", "\(Int(bitPattern: layer))"),
      // The layer's clock is mpv's own. In its other way of showing, that clock goes back at a seek, and on macOS 27 the
      // whole display can hang for it.
      ("avfoundation-presentation", "host"),
    ]
    // The decoded picture goes to the layer as it is, without a copy.
    options.append(("hwdec", hasHardwareDecoder ? "videotoolbox" : "no"))
    #if os(iOS)
      // The session is ours: mpv leaves its category alone, and our patch keeps it from switching it off.
      options += [("ao", "avfoundation,audiounit"), ("audio-exclusive", "yes")]
    #elseif os(macOS)
      options += [("ao", "coreaudio,avfoundation")]
    #endif
    // For Chinese and Japanese signs in a styled subtitle, as in `AssPainter`.
    options.append(("sub-fallback-font", AssPainter.signsFamily))
    return options
  }

  #if os(iOS)
    let queuesSound = true
  #else
    let queuesSound = false
  #endif

  #if targetEnvironment(simulator)
    // Its VideoToolbox decodes on the processor, and not everything.
    let hasHardwareDecoder = false
  #else
    let hasHardwareDecoder = true
  #endif

  func decodes(_ codec: String) -> Bool {
    let types = [
      "h264": kCMVideoCodecType_H264, "hevc": kCMVideoCodecType_HEVC, "av1": kCMVideoCodecType_AV1,
      "vp9": kCMVideoCodecType_VP9,
    ]
    return hasHardwareDecoder && types[codec].map(VTIsHardwareDecodeSupported) == true
  }

  var screenLines: Int? { Screens.lines }

  var picturesShown: Int? { pictures.ask(view.display) }

  func attach(to surface: (any PlayerSurface)?) {
    let next = surface as? PlayerContainerView
    if let container, container !== next { container.show(nil) }
    container = next
    let display = view.display
    next?.show(PlayerPicture(view: view) { display.videoGravity = $0 })
    next?.apply(settings)
  }

  func apply(_ settings: SkySettings) {
    self.settings = settings
    container?.apply(settings)
    #if os(iOS)
      pip.comesByItself = settings.autoPip
    #endif
    pip.offersSeek = settings.offersSeek
  }

  func enterPip(then answer: @escaping @MainActor (Bool) -> Void) { pip.enter(then: answer) }
  func callPipOff() { pip.callOff() }
  func closePip() { pip.close() }
  func follow(_ shown: SkySnapshot) { pip.follow(shown) }

  var playsElsewhere: Bool {
    #if os(iOS)
      AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .airPlay }
    #elseif os(macOS)
      false
    #endif
  }

  func hidePicture(_ isHidden: Bool) { view.isEmpty = isHidden }

  func still(size: CGSize?) -> (any PictureStill)? {
    container?.window == nil ? nil : LayerStill(of: view.display, size: size)
  }

  func show(_ card: SkyCard?) { self.card.show(card) }

  func prepare(then ready: @escaping @MainActor () -> Void) {
    // Another film begins, or AetherEngine's goes on in here.
    LastFilm.ofThisApp.forget()
    #if os(iOS)
      SoundSession.ask(SoundSession.takeForAFilm) { _ in ready() }
    #elseif os(macOS)
      ready()
    #endif
  }

  func leave(forNext: Bool, then done: @escaping @MainActor () -> Void) {
    #if os(iOS)
      if !forNext {
        return SoundSession.ask {
          try $0.setActive(false, options: .notifyOthersOnDeactivation)
        } then: { _ in
          done()
        }
      }
    #endif
    done()
  }
}
