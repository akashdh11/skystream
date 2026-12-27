import Flutter
import os
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var downloadContinuedProcessingChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Only the delegate is installed here. Authorisation is deliberately NOT
    // requested at launch: the app posts no notification until a download
    // exists, so a cold-start prompt has no context, and it is the single most
    // common reason a user denies notifications permanently. The request is
    // raised in-context by the first download
    // (lib/common/downloads/ios_downloads.dart).
    UNUserNotificationCenter.current().delegate = self

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // This is required to show notifications while the app is in the foreground
  override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    // That a download has stopped (background_downloader's NotificationType
    // .error) is news only for somebody who isn't here: the app tries it again
    // by itself, or shows what is the matter.
    if notification.request.content.userInfo["notificationType"] as? Int == 2 {
      completionHandler([])
      return
    }
    completionHandler([.banner, .list, .sound, .badge])
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    Nearby.register(with: engineBridge.applicationRegistrar.messenger())

    let channel = FlutterMethodChannel(
      name: "dev.akash.skystream/download_continued_processing",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { call, result in
#if os(iOS)
      if call.method == "keepAwake" {
        let isOn = (call.arguments as? [String: Any])?["isOn"] as? Bool ?? false
        Task { @MainActor in
          TimeOutOfSight.shared.isWanted = isOn
          result(true)
        }
        return
      }

      guard #available(iOS 26.0, *) else {
        result(false)
        return
      }

      guard let arguments = call.arguments as? [String: Any],
            let taskId = arguments["taskId"] as? String else {
        result(
          FlutterError(
            code: "INVALID_ARGUMENTS",
            message: "taskId is required",
            details: nil
          )
        )
        return
      }

      Task { @MainActor in
        do {
          let manager = DownloadContinuedProcessingManager.shared

          switch call.method {
          case "start", "update":
            guard let title = arguments["title"] as? String else {
              result(
                FlutterError(
                  code: "INVALID_ARGUMENTS",
                  message: "title is required",
                  details: nil
                )
              )
              return
            }

            let snapshot = DownloadContinuedProcessingManager.Snapshot(
              title: title,
              subtitle: arguments["subtitle"] as? String ?? "",
              bytes: (arguments["bytes"] as? NSNumber)?.int64Value ?? 0,
              totalBytes: (arguments["totalBytes"] as? NSNumber)?.int64Value ?? 0
            )
            if call.method == "start" {
              result(try manager.start(taskId: taskId, snapshot: snapshot))
            } else {
              manager.update(taskId: taskId, snapshot: snapshot)
              result(true)
            }

          case "end":
            manager.end(
              taskId: taskId,
              isDone: arguments["isDone"] as? Bool ?? false,
              title: arguments["title"] as? String,
              subtitle: arguments["subtitle"] as? String
            )
            result(true)

          default:
            result(FlutterMethodNotImplemented)
          }
        } catch {
          result(
            FlutterError(
              code: "CONTINUED_PROCESSING_ERROR",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
#else
      result(false)
#endif
    }

#if os(iOS)
    if #available(iOS 26.0, *) {
      DownloadContinuedProcessingManager.shared.cancellationHandler = {
        [weak channel] taskId, isPaused in
        // Its answer comes on the main thread, once Dart has paused the film.
        channel?.invokeMethod(
          "cancel",
          arguments: ["taskId": taskId],
          result: { _ in isPaused() }
        )
      }
    }
#endif

    downloadContinuedProcessingChannel = channel

    // The player turns a handset to fit the video and lets go on the way out,
    // but iOS keeps a turned interface for as long as it is still allowed: the
    // app stayed sideways in an upright hand, and for good under the rotation
    // lock. The player asks here for the device's own orientation, which UIKit
    // reports with the lock applied.
    let orientationChannel = FlutterMethodChannel(
      name: "dev.akash.skystream/orientation",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    orientationChannel.setMethodCallHandler { call, result in
      guard call.method == "followDevice" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let fallback = (call.arguments as? [String: Any])?["fallback"] as? String
      // A turn of the main queue later, after the engine has applied the
      // release the player sent first.
      DispatchQueue.main.async {
        AppDelegate.followDeviceOrientation(fallback: fallback)
        result(nil)
      }
    }

    // What the player sizes its read-ahead from (lib/core/providers/device_memory.dart).
    let memoryChannel = FlutterMethodChannel(
      name: "dev.akash.skystream/device_memory",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    memoryChannel.setMethodCallHandler { call, result in
      guard call.method == "read" else {
        result(FlutterMethodNotImplemented)
        return
      }
      var reading: [String: Any] = [
        "totalMb": Int(ProcessInfo.processInfo.physicalMemory / 1_048_576),
        "lowRam": false,
      ]
      // What this app may still allocate before iOS ends it: what a buffer
      // competes for. The simulator has no such limit and reports 0.
      let available = os_proc_available_memory()
      if available > 0 {
        reading["freeMb"] = Int(available / 1_048_576)
      }
      // The app's own footprint, as that limit counts it: what the QoE
      // suite's memory rows record (P2 Part 2).
      var vmInfo = task_vm_info_data_t()
      var count = mach_msg_type_number_t(
        MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
      )
      let status = withUnsafeMutablePointer(to: &vmInfo) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
      }
      if status == KERN_SUCCESS {
        reading["physFootprintMb"] = Int(vmInfo.phys_footprint / 1_048_576)
      }
      result(reading)
    }

    // What the system has kept of a download, with another request in it
    // (lib/common/downloads/package_downloader.dart).
    let keptDownloadChannel = FlutterMethodChannel(
      name: "dev.akash.skystream/kept_download",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    keptDownloadChannel.setMethodCallHandler { call, result in
      guard call.method == "ask", let it = call.arguments as? [String: Any],
        let kept = it["kept"] as? FlutterStandardTypedData,
        let url = (it["address"] as? String).flatMap(URL.init(string:)),
        let headers = it["headers"] as? [String: String]
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(
        KeptDownload.asking(url, headers: headers, in: kept.data)
          .map(FlutterStandardTypedData.init(bytes:))
      )
    }

    // How much room the drive of a folder has, and how large one file may be
    // there (lib/common/downloads/free_space.dart).
    let storageChannel = FlutterMethodChannel(
      name: "skystream/storage",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    storageChannel.setMethodCallHandler { call, result in
      guard let folder = call.arguments as? String,
        ["room", "keepFromBackup"].contains(call.method)
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      if call.method == "keepFromBackup" {
        // It counts for all that is in the folder
        // (lib/common/downloads/ios_downloads.dart).
        var url = URL(fileURLWithPath: folder, isDirectory: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        do {
          try url.setResourceValues(values)
          result(true)
        } catch {
          result(FlutterError(code: "BACKUP", message: nil, details: nil))
        }
        return
      }
      // Off the main queue: a drive that has gone can hold the answer up.
      DispatchQueue.global(qos: .userInitiated).async {
        let room = AppDelegate.room(of: folder)
        DispatchQueue.main.async { result(room) }
      }
    }
  }

  /// What may still be written on the drive of `folder`, and how large one file
  /// may be there. The room that the system makes for something important counts
  /// what it can clear away. A drive that isn't its own has no such number and
  /// says 0, so the larger of the two is the answer. One that doesn't even tell
  /// how large it is, as some folders of other computers, isn't full: nothing is
  /// known of it.
  private static func room(of folder: String) -> [String: Any] {
    let keys: Set<URLResourceKey> = [
      .volumeAvailableCapacityKey,
      .volumeAvailableCapacityForImportantUsageKey,
      .volumeMaximumFileSizeKey,
      .volumeTotalCapacityKey,
    ]
    guard
      let values = try? URL(fileURLWithPath: folder, isDirectory: true)
        .resourceValues(forKeys: keys)
    else { return [:] }
    var room: [String: Any] = [:]
    let plain = values.volumeAvailableCapacity.map { Int64($0) }
    let important = values.volumeAvailableCapacityForImportantUsage
    if values.volumeTotalCapacity != 0,
      let free = [plain, important].compactMap({ $0 }).max()
    {
      room["free"] = free
    }
    if let largest = values.volumeMaximumFileSize, largest > 0 {
      room["largestFile"] = Int64(largest)
    }
    return room
  }

  /// Turns the app to the device's orientation. Face up, face down, or no
  /// reading at all (a simulator has no accelerometer) turns it to `fallback`
  /// instead, the way it was before the player turned it.
  private static func followDeviceOrientation(fallback: String?) {
    let mask: UIInterfaceOrientationMask
    switch UIDevice.current.orientation {
    case .portrait: mask = .portrait
    case .portraitUpsideDown: mask = .portraitUpsideDown
    // A device turned left shows its interface turned right.
    case .landscapeLeft: mask = .landscapeRight
    case .landscapeRight: mask = .landscapeLeft
    default:
      switch fallback {
      case "portrait": mask = .portrait
      case "landscape": mask = .landscape
      default: return
      }
    }
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
    }
  }
}
