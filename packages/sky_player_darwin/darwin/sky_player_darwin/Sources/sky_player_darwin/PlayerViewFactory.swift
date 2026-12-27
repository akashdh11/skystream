#if os(iOS)
  import Flutter
  import UIKit
#elseif os(macOS)
  import AppKit
  import FlutterMacOS
#endif
import SkyPlayerCore

/// Makes the views for Flutter's `dev.akash.skyplayer/view`, each for the player that its `playerId` names.
@MainActor
final class PlayerViewFactory: NSObject, @preconcurrency FlutterPlatformViewFactory {
  static let viewType = "dev.akash.skyplayer/view"

  private let registry: PlayerRegistry

  init(registry: PlayerRegistry) {
    self.registry = registry
  }

  #if os(iOS)
    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments: Any?) -> FlutterPlatformView {
      PlayerPlatformView(PlayerContainerView(frame: frame), of: player(in: arguments))
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
  #elseif os(macOS)
    func create(withViewIdentifier viewId: Int64, arguments: Any?) -> NSView {
      PlayerPlatformView(PlayerContainerView(frame: .zero), of: player(in: arguments))
    }

    func createArgsCodec() -> (FlutterMessageCodec & NSObjectProtocol)? { FlutterStandardMessageCodec.sharedInstance() }
  #endif

  /// Nil for one that is gone already. Its view stays black.
  private func player(in arguments: Any?) -> DarwinPlayer? {
    let id = (arguments as? [String: Any])?["playerId"] as? NSNumber
    return id.flatMap { registry.player($0.int64Value) }
  }
}

// What Flutter holds for as long as the surface is in its tree. The container shows the player for all of that time,
// not only while it is in a window: on iOS, Flutter takes it out of there whenever something covers it.
#if os(iOS)
  @MainActor
  private final class PlayerPlatformView: NSObject, FlutterPlatformView {
    private let container: PlayerContainerView
    private weak var player: DarwinPlayer?

    init(_ container: PlayerContainerView, of player: DarwinPlayer?) {
      self.container = container
      self.player = player
      super.init()
      player?.attach(container)
    }

    deinit {
      let (container, player) = (container, player)
      MainActor.assumeIsolated { player?.detach(container) }
    }

    nonisolated func view() -> UIView { MainActor.assumeIsolated { container } }
  }
#elseif os(macOS)
  /// On a Mac Flutter wants the view itself. This one stands around the container, whose player may hold it for longer.
  @MainActor
  private final class PlayerPlatformView: NSView {
    private let container: PlayerContainerView
    private weak var player: DarwinPlayer?

    init(_ container: PlayerContainerView, of player: DarwinPlayer?) {
      self.container = container
      self.player = player
      super.init(frame: .zero)
      container.autoresizingMask = [.width, .height]
      addSubview(container)
      player?.attach(container)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("It is made in code only") }

    deinit {
      let (container, player) = (container, player)
      MainActor.assumeIsolated { player?.detach(container) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
#endif
