import AVFoundation
import SkyPlayerCore

#if canImport(UIKit)
  import UIKit
  typealias NativeView = UIView
#elseif canImport(AppKit)
  import AppKit
  typealias NativeView = NSView
#endif

/// What a backend shows: a view with its engine's picture layer in it. The engine may change that layer at any time, so
/// the backend says how the one of the moment gets its gravity.
@MainActor
struct PlayerPicture {
  let view: NativeView
  let setGravity: @MainActor (AVLayerVideoGravity) -> Void
}

/// Where a player shows: its picture at the back, and above it the layer for the subtitles that are drawn here. Every
/// touch and click belongs to Flutter's controls, so it takes none.
///
/// Nothing moves by an animation of its own, which Core Animation would otherwise add to each change of a layer.
@MainActor
final class PlayerContainerView: NativeView, PlayerSurface {
  /// On macOS 27 the whole display can hang when a sample-buffer layer is pulled out while it shows (plezy#2823). So a
  /// view that goes is hidden first, and leaves its parent this many seconds later.
  static let hiddenBeforeItLeaves = 0.2

  /// Between this view and the picture, so that a zoom leaves the subtitles where they are.
  private let stage = PictureStage()
  private var picture: PlayerPicture?
  /// The last picture of what was open, above whatever comes on the stage. A plain layer: it may go while it shows.
  private var last: LayerStill?
  private let lastLayer = CALayer()
  private let above = PictureStage()
  private var subtitles: NativeView?
  /// The hidden views, each with what takes it out.
  private var leaving: [ObjectIdentifier: DispatchWorkItem] = [:]
  private var fit = SkyVideoFit.fit
  private var zoom = SkyVideoTransform()

  override init(frame: CGRect) {
    super.init(frame: frame)
    #if canImport(UIKit)
      backgroundColor = .black
      isUserInteractionEnabled = false
    #elseif canImport(AppKit)
      wantsLayer = true
      layer?.backgroundColor = .black
      stage.wantsLayer = true
      above.wantsLayer = true
    #endif
    clipsToBounds = true
    addSubview(stage)
    addSubview(above)
    lastLayer.isHidden = true
    let layer: CALayer? = above.layer
    layer?.addSublayer(lastLayer)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("It is made in code only") }

  /// Shows `picture`, and `subtitles` above it. Nil takes them off. A view that Flutter has just made for the same
  /// player gets them from the one before it.
  func show(_ picture: PlayerPicture?, subtitles: NativeView? = nil) {
    still {
      swap(self.picture?.view, for: picture?.view, in: stage)
      swap(self.subtitles, for: subtitles, in: self)
      self.picture = picture
      self.subtitles = subtitles
      picture?.setGravity(gravity)
      arrange()
    }
  }

  var showsLast: Bool { last != nil }

  func show(still: (any PictureStill)?) {
    self.still {
      last = still as? LayerStill
      lastLayer.contents = last?.image
      lastLayer.isHidden = last == nil
      lastLayer.wantsExtendedDynamicRangeContent = last?.isHdr == true
      arrange()
    }
  }

  /// Takes the fit and the transform from `settings`. Both are for the picture alone.
  func apply(_ settings: SkySettings) {
    still {
      if fit != settings.fit {
        fit = settings.fit
        picture?.setGravity(gravity)
      }
      zoom = settings.transform
      arrange()
    }
  }

  /// How high a 16:9 picture gets in here, in pixels. Nil: it isn't in a window.
  var lines: Int? {
    #if canImport(UIKit)
      let scale = window?.screen.scale
    #elseif canImport(AppKit)
      let scale = window?.backingScaleFactor
    #endif
    return scale.flatMap { ScreenCover.lines(ofView: bounds.width * $0, bounds.height * $0) }
  }

  private var gravity: AVLayerVideoGravity {
    switch fit {
    // No engine here offers `original`.
    case .fit, .original: .resizeAspect
    case .crop: .resizeAspectFill
    case .stretch: .resize
    }
  }

  private func swap(_ old: NativeView?, for new: NativeView?, in parent: NativeView) {
    // The old one may be in another container by now.
    if let old, old !== new, old.superview === parent { letGo(of: old, in: parent) }
    guard let new else { return }
    leaving.removeValue(forKey: ObjectIdentifier(new))?.cancel()
    new.isHidden = false
    if new.superview !== parent { parent.addSubview(new) }
  }

  private func letGo(of view: NativeView, in parent: NativeView) {
    view.isHidden = true
    // It keeps the view, and this container too, which Flutter may drop meanwhile.
    let leave = DispatchWorkItem {
      MainActor.assumeIsolated {
        self.leaving[ObjectIdentifier(view)] = nil
        if view.superview === parent { view.removeFromSuperview() }
      }
    }
    leaving[ObjectIdentifier(view)] = leave
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.hiddenBeforeItLeaves, execute: leave)
  }

  private func arrange() {
    for stage in [stage, above] {
      stage.frame = bounds
      let layer: CALayer? = stage.layer
      layer?.sublayerTransform = zoomed(in: bounds.size, around: layer?.anchorPoint ?? .zero)
    }
    // What the next container has by now is no longer ours to lay out.
    if let view = picture?.view, view.superview === stage { view.frame = stage.bounds }
    if let subtitles, subtitles.superview === self { subtitles.frame = bounds }
    if let last { lastLayer.frame = place(of: last.size) }
  }

  /// Where `gravity` puts a picture of this shape.
  private func place(of size: CGSize) -> CGRect {
    let box = above.bounds
    guard fit != .stretch, size.width > 0, size.height > 0 else { return box }
    let scales = (box.width / size.width, box.height / size.height)
    let scale = fit == .crop ? max(scales.0, scales.1) : min(scales.0, scales.1)
    let (width, height) = (size.width * scale, size.height * scale)
    return CGRect(x: box.midX - width / 2, y: box.midY - height / 2, width: width, height: height)
  }

  /// The contract scales around the middle. A layer does it around its anchor, which AppKit puts into a corner.
  private func zoomed(in size: CGSize, around anchor: CGPoint) -> CATransform3D {
    let scale = zoom.scale
    let x = (1 - scale) * (0.5 - anchor.x) + zoom.panX
    let y = (1 - scale) * (0.5 - anchor.y) + zoom.panY
    return CATransform3DScale(CATransform3DMakeTranslation(x * size.width, y * size.height, 0), scale, scale, 1)
  }

  private func still(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }

  #if canImport(UIKit)
    override func layoutSubviews() {
      super.layoutSubviews()
      still(arrange)
    }
  #elseif canImport(AppKit)
    override func layout() {
      super.layout()
      still(arrange)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  #endif
}

private final class PictureStage: NativeView {
  #if canImport(AppKit)
    // As on iOS, y goes down: in the layer too, as AppKit gives it the view's geometry.
    override var isFlipped: Bool { true }
  #endif
}
