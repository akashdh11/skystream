#if os(iOS)
import BackgroundTasks
import Foundation
import UIKit

@available(iOS 26.0, *)
private enum DownloadContinuedProcessingError: LocalizedError {
  case registrationRejected(String)

  var errorDescription: String? {
    switch self {
    case .registrationRejected(let identifier):
      return "BGTaskScheduler rejected registration for \(identifier)."
    }
  }
}

/// Owns iOS 26 BGContinuedProcessingTask instances for downloads.
///
/// The system renders the Dynamic Island and Lock Screen UI, in the words that
/// the Dart side gives (lib/common/downloads/ios_downloads.dart).
/// background_downloader remains responsible for the actual URLSession
/// transfer; this class only supplies system progress and cancellation.
@available(iOS 26.0, *)
@MainActor
final class DownloadContinuedProcessingManager {
  static let shared = DownloadContinuedProcessingManager()

  struct Snapshot {
    var title: String
    var subtitle: String
    var bytes: Int64
    var totalBytes: Int64
  }

  /// Is told which download was cancelled, and calls back once it stands still.
  var cancellationHandler: ((String, @escaping () -> Void) -> Void)?

  /// iOS ends a display that doesn't move after some time, in the same way as a
  /// person's Cancel. The download itself goes on.
  private static let stalledAfter: TimeInterval = 20

  /// How long the pause is waited for. The app can be put to sleep as soon as the
  /// task is completed, and iOS ends an app that takes too long.
  private static let pausesWithin: TimeInterval = 3

  private let scheduler = BGTaskScheduler.shared
  private var activeTasks: [String: BGContinuedProcessingTask] = [:]
  private var snapshots: [String: Snapshot] = [:]
  private var identifiers: [String: String] = [:]
  /// When the bytes of each have last become more.
  private var grewAt: [String: Date] = [:]
  private var registeredIdentifiers = Set<String>()

  private init() {}

  func start(taskId: String, snapshot: Snapshot) throws -> Bool {
    // Apple requires submission to originate from an explicit foreground
    // action. A restored automatic download therefore keeps using the normal
    // URLSession path without creating unexpected system UI.
    guard UIApplication.shared.applicationState == .active else {
      return false
    }

    snapshots[taskId] = snapshot
    grewAt[taskId] = Date()

    // The system has it already, and shows it now or in a moment.
    if identifiers[taskId] != nil {
      if let active = activeTasks[taskId] { apply(snapshot, to: active) }
      return true
    }

    let identifier = taskIdentifier(for: taskId)

    if !registeredIdentifiers.contains(identifier) {
      let accepted = scheduler.register(
        forTaskWithIdentifier: identifier,
        using: DispatchQueue.main
      ) { [weak self] task in
        guard let continuedTask = task as? BGContinuedProcessingTask else {
          task.setTaskCompleted(success: false)
          return
        }

        Task { @MainActor in
          self?.attach(continuedTask, taskId: taskId)
        }
      }

      guard accepted else {
        throw DownloadContinuedProcessingError.registrationRejected(identifier)
      }
      registeredIdentifiers.insert(identifier)
    }

    let request = BGContinuedProcessingTaskRequest(
      identifier: identifier,
      title: snapshot.title,
      subtitle: snapshot.subtitle
    )
    request.strategy = .queue
    try scheduler.submit(request)
    identifiers[taskId] = identifier
    return true
  }

  func update(taskId: String, snapshot: Snapshot) {
    guard let before = snapshots[taskId] else { return }
    if snapshot.bytes > before.bytes { grewAt[taskId] = Date() }
    snapshots[taskId] = snapshot

    if let task = activeTasks[taskId] {
      apply(snapshot, to: task)
    }
  }

  /// Takes the progress away. With a title it says these last words.
  func end(taskId: String, isDone: Bool, title: String?, subtitle: String?) {
    cancelPendingRequest(for: taskId)

    if let task = activeTasks.removeValue(forKey: taskId) {
      if isDone {
        if task.progress.totalUnitCount <= 0 {
          task.progress.totalUnitCount = 1
        }
        task.progress.completedUnitCount = task.progress.totalUnitCount
      }
      if let title {
        task.updateTitle(title, subtitle: subtitle ?? "")
      }
      task.expirationHandler = nil
      task.setTaskCompleted(success: isDone)
    }

    forget(taskId)
  }

  private func forget(_ taskId: String) {
    activeTasks.removeValue(forKey: taskId)
    snapshots.removeValue(forKey: taskId)
    identifiers.removeValue(forKey: taskId)
    grewAt.removeValue(forKey: taskId)
  }

  private func attach(
    _ task: BGContinuedProcessingTask,
    taskId: String
  ) {
    activeTasks[taskId] = task

    task.expirationHandler = { [weak self, weak task] in
      Task { @MainActor in
        guard let task else { return }
        guard let self else {
          task.setTaskCompleted(success: false)
          return
        }
        self.expire(task, taskId: taskId)
      }
    }

    if let snapshot = snapshots[taskId] {
      apply(snapshot, to: task)
    } else {
      task.progress.totalUnitCount = 1000
      task.progress.completedUnitCount = 0
    }
  }

  private func expire(_ task: BGContinuedProcessingTask, taskId: String) {
    let hasStalled = grewAt[taskId].map {
      Date().timeIntervalSince($0) >= Self.stalledAfter
    } ?? false
    // First: what Dart says of the pause finds no task here any more.
    forget(taskId)

    var isCompleted = false
    let complete = {
      if isCompleted { return }
      isCompleted = true
      task.setTaskCompleted(success: false)
    }
    // Only the display goes. iOS's own session goes on with the film, and a
    // stream goes on when the app is in front again.
    guard !hasStalled, let cancellationHandler else { return complete() }
    DispatchQueue.main.asyncAfter(
      deadline: .now() + Self.pausesWithin,
      execute: complete
    )
    cancellationHandler(taskId, complete)
  }

  private func apply(
    _ snapshot: Snapshot,
    to task: BGContinuedProcessingTask
  ) {
    if snapshot.totalBytes > 0 {
      task.progress.totalUnitCount = snapshot.totalBytes
      task.progress.completedUnitCount = min(
        max(snapshot.bytes, 0),
        snapshot.totalBytes
      )
    } else {
      task.progress.totalUnitCount = 1000
      task.progress.completedUnitCount = 0
    }

    task.updateTitle(snapshot.title, subtitle: snapshot.subtitle)
  }

  private func cancelPendingRequest(for taskId: String) {
    guard let identifier = identifiers[taskId] else { return }
    scheduler.cancel(taskRequestWithIdentifier: identifier)
  }

  private func taskIdentifier(for taskId: String) -> String {
    let bundleId = Bundle.main.bundleIdentifier ?? "dev.akash.skystream"
    let safeSuffix = taskId.replacingOccurrences(
      of: "[^A-Za-z0-9_-]",
      with: "-",
      options: .regularExpression
    )
    let suffix = safeSuffix.isEmpty
      ? UUID().uuidString
      : String(safeSuffix.prefix(80))
    return "\(bundleId).download.\(suffix)"
  }
}

/// The half minute that iOS gives an app which goes out of sight, when it asks:
/// a stream is saved by the app itself (lib/common/downloads/shared_executor.dart),
/// so what is under way comes to its end, and the last seconds of a film are
/// there when its owner comes back.
@MainActor
final class TimeOutOfSight {
  static let shared = TimeOutOfSight()

  /// Whether a stream is being saved.
  var isWanted = false {
    didSet { if !isWanted { end() } }
  }

  private var task = UIBackgroundTaskIdentifier.invalid

  private init() {
    let center = NotificationCenter.default
    center.addObserver(
      self,
      selector: #selector(begin),
      name: UIApplication.didEnterBackgroundNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(end),
      name: UIApplication.willEnterForegroundNotification,
      object: nil
    )
  }

  @objc private func begin() {
    guard isWanted, task == .invalid else { return }
    task = UIApplication.shared.beginBackgroundTask(withName: "stream") {
      [weak self] in self?.end()
    }
  }

  @objc private func end() {
    guard task != .invalid else { return }
    UIApplication.shared.endBackgroundTask(task)
    task = .invalid
  }
}
#endif
