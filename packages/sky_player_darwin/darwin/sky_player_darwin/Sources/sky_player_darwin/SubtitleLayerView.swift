import QuartzCore

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// The layer for subtitles that are drawn here: some small pictures, each in its place above the film's.
@MainActor
final class SubtitleLayerView: NativeView {
  /// It has another size, or stands on another screen.
  var onChange: @MainActor () -> Void = {}
  /// Pixels to a point, on the screen where it stands.
  private(set) var scale = 1.0
  /// One for each picture. They stay for the next line.
  private var layers: [CALayer] = []

  override init(frame: CGRect) {
    super.init(frame: frame)
    #if canImport(UIKit)
      isUserInteractionEnabled = false
    #elseif canImport(AppKit)
      wantsLayer = true
    #endif
    #if DEBUG
      Self.newest = self
    #endif
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("It is made in code only") }

  /// In the place of whatever showed before. Each `place` is in points, with y going down.
  func show(_ pictures: [(image: CGImage, place: CGRect)]) {
    guard !pictures.isEmpty || layers.contains(where: { !$0.isHidden }) else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    while layers.count < pictures.count {
      let new = CALayer()
      let own: CALayer? = layer
      own?.addSublayer(new)
      layers.append(new)
    }
    for (index, layer) in layers.enumerated() {
      let picture = index < pictures.count ? pictures[index] : nil
      layer.isHidden = picture == nil
      layer.contents = picture?.image
      if let picture { layer.frame = picture.place }
    }
    CATransaction.commit()
  }

  #if DEBUG
    /// For the tests on a device.
    static private(set) weak var newest: SubtitleLayerView?
  #endif

  /// What shows now, for the tests.
  var shown: [(image: CGImage, place: CGRect)] {
    layers.filter { !$0.isHidden }.map { (image: $0.contents as! CGImage, place: $0.frame) }
  }

  /// Nil: on none.
  private func stands(at scale: CGFloat?) {
    if let scale { self.scale = scale }
    onChange()
  }

  #if canImport(UIKit)
    override func layoutSubviews() {
      super.layoutSubviews()
      onChange()
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      stands(at: window?.screen.scale)
    }
  #elseif canImport(AppKit)
    // As on iOS, y goes down.
    override var isFlipped: Bool { true }

    override func layout() {
      super.layout()
      onChange()
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      stands(at: window?.backingScaleFactor)
    }

    override func viewDidChangeBackingProperties() {
      super.viewDidChangeBackingProperties()
      stands(at: window?.backingScaleFactor)
    }
  #endif
}
