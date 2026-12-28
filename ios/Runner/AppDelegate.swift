import AVFoundation
import Flutter
import UIKit
import UserNotifications

#if canImport(ActivityKit)
import ActivityKit
#endif

#if canImport(WidgetKit)
import WidgetKit
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var liveActivityChannel: FlutterMethodChannel?
  private var widgetSyncChannel: FlutterMethodChannel?
  private var audioChannel: FlutterMethodChannel?
  private var mediaExportChannel: FlutterMethodChannel?
  private var activityQueueTask: Task<Void, Never>?

  /// Serializes all ActivityKit updates/ends on main queue so rapid startOrUpdate
  /// & endKinds calls never race out of order or access `activityQueueTask` off-main.
  private func enqueueActivityWork(_ work: @escaping () async -> Void) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      let prev = self.activityQueueTask
      self.activityQueueTask = Task {
        await prev?.value
        await work()
      }
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.scheme?.lowercased() == "dotaro", let host = url.host, !host.isEmpty {
      DotaroSharedStore.setPendingDeepLink(host)
      NotificationCenter.default.post(
        name: Notification.Name("DotaroDeepLinkReceived"),
        object: host
      )
    }
    return super.application(app, open: url, options: options)
  }

  /// Automatically elevates EVERY delivered Dotaro notification (Schedules,
  /// Deadlines, Bill Due Alerts, Birthdays, Hydration, Bedtime) straight into
  /// the iPhone Dynamic Island & Lock Screen Live Activity when enabled!
  @available(iOS 10.0, *)
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let content = notification.request.content
    if DotaroSharedStore.loadSnapshot().safeDynamicIslandAlerts {
      presentNotificationOnDynamicIsland(title: content.title, body: content.body)
    }
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound, .badge])
    } else {
      completionHandler([.alert, .sound, .badge])
    }
  }

  private func presentNotificationOnDynamicIsland(title: String, body: String) {
    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
      let lower = title.lowercased()
      let badge: String
      let accent: String
      let kind: String
      if lower.contains("bill") || lower.contains("subscription") {
        badge = "BILL DUE"
        accent = "terracotta"
        kind = "bill"
      } else if lower.contains("birthday") {
        badge = "BIRTHDAY"
        accent = "amber"
        kind = "birthday"
      } else if lower.contains("hydration") || lower.contains("water") {
        badge = "HYDRATION"
        accent = "teal"
        kind = "hydration"
      } else if lower.contains("sleep") || lower.contains("bedtime") {
        badge = "SLEEP WATCH"
        accent = "indigo"
        kind = "sleep_watch"
      } else if lower.contains("study") || lower.contains("flashcard") {
        badge = "STUDY REVIEW"
        accent = "indigo"
        kind = "study"
      } else if lower.contains("d-day") || lower.contains("countdown") {
        badge = "D-DAY"
        accent = "terracotta"
        kind = "countdown"
      } else if lower.contains("sidestore") || lower.contains("refresh dotaro") {
        badge = "SIDESTORE"
        accent = "amber"
        kind = "sidestore"
      } else if lower.contains("due") || lower.contains("deadline") {
        badge = "DEADLINE"
        accent = "terracotta"
        kind = "alert"
      } else {
        badge = "DOTARO ALERT"
        accent = "indigo"
        kind = "alert"
      }

      let now = Date()
      let end = now.addingTimeInterval(900)
      let state = DotaroActivityAttributes.ContentState(
        title: title.isEmpty ? (body.isEmpty ? "Dotaro Reminder" : body) : title,
        badge: badge,
        accent: accent,
        kind: kind,
        startEpochMs: now.timeIntervalSince1970 * 1000.0,
        endEpochMs: end.timeIntervalSince1970 * 1000.0,
        isPaused: false,
        pausedRemainingSeconds: 900
      )
      let activityContent = ActivityContent(state: state, staleDate: end)

      enqueueActivityWork {
        if let existing = Activity<DotaroActivityAttributes>.activities.first {
          // Only elevate if not interrupting an active GPS run, Gym rest, Focus, or manually Pinned item
          let activeKind = existing.content.state.kind
          let replaceable: Set<String> = [
            "alert", "bill", "birthday", "hydration", "sleep_watch", "study", "countdown", "sidestore"
          ]
          if replaceable.contains(activeKind) {
            await existing.update(activityContent)
          }
        } else {
          do {
            let attrs = DotaroActivityAttributes(activityId: kind)
            _ = try Activity<DotaroActivityAttributes>.request(
              attributes: attrs,
              content: activityContent,
              pushType: nil
            )
          } catch {}
        }
      }
    }
    #endif
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DotaroLiveActivityPlugin") {
      let channel = FlutterMethodChannel(
        name: "app.dotaro/live_activity",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleLiveActivityCall(call: call, result: result)
      }
      self.liveActivityChannel = channel

      // Push warm-resume dotaro:// widget & Dynamic Island taps straight to Flutter;
      // ONLY drain the persisted pending link if Dart actually handled the callback,
      // so cold-start deep links before Dart registers its handler are NEVER lost!
      NotificationCenter.default.addObserver(
        forName: Notification.Name("DotaroDeepLinkReceived"),
        object: nil,
        queue: .main
      ) { [weak self] notif in
        guard let host = notif.object as? String, !host.isEmpty else { return }
        self?.liveActivityChannel?.invokeMethod("onDeepLink", arguments: host) { res in
          if res is FlutterError { return }
          if let obj = res as AnyObject?, obj === FlutterMethodNotImplemented { return }
          _ = DotaroSharedStore.drainPendingDeepLink()
        }
      }

      let widgetChannel = FlutterMethodChannel(
        name: "app.dotaro/widget_sync",
        binaryMessenger: registrar.messenger()
      )
      widgetChannel.setMethodCallHandler { [weak self] call, result in
        self?.handleWidgetSyncCall(call: call, result: result)
      }
      self.widgetSyncChannel = widgetChannel

      let audio = FlutterMethodChannel(
        name: "app.dotaro/audio",
        binaryMessenger: registrar.messenger()
      )
      audio.setMethodCallHandler { [weak self] call, result in
        self?.handleAudioCall(call: call, result: result)
      }
      self.audioChannel = audio

      DotaroAudioEngine.shared.onStreamStateChanged = { [weak self] state in
        DispatchQueue.main.async {
          self?.audioChannel?.invokeMethod("onStreamState", arguments: state)
        }
      }
      DotaroAudioEngine.shared.onRemoteCommand = { [weak self] cmd in
        DispatchQueue.main.async {
          self?.audioChannel?.invokeMethod("onRemoteCommand", arguments: cmd)
        }
      }
      DotaroAudioEngine.shared.onPositionUpdate = { [weak self] pos, dur in
        DispatchQueue.main.async {
          self?.audioChannel?.invokeMethod(
            "onPositionUpdate",
            arguments: ["position": pos, "duration": dur]
          )
        }
      }

      let exportChan = FlutterMethodChannel(
        name: "app.dotaro/media_export",
        binaryMessenger: registrar.messenger()
      )
      exportChan.setMethodCallHandler { [weak self] call, result in
        self?.handleMediaExportCall(call: call, result: result)
      }
      self.mediaExportChannel = exportChan
    }
  }

  /// Native iOS H.264 `.mp4` Motion Run Replay encoder powered by Apple's built-in
  /// `AVAssetWriter` (0 MB extra app bloat, ready for Instagram Stories / Reels / Photos!).
  private func handleMediaExportCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "encodeFramesToMp4",
          let args = call.arguments as? [String: Any],
          let framePaths = args["framePaths"] as? [String],
          let outputPath = args["outputPath"] as? String,
          !framePaths.isEmpty else {
      result(nil)
      return
    }
    let fps = Int32((args["fps"] as? NSNumber)?.intValue ?? 15)
    let rawW = (args["width"] as? NSNumber)?.intValue ?? 540
    let rawH = (args["height"] as? NSNumber)?.intValue ?? 676
    // H.264 (4:2:0 YUV) strictly requires even width & height!
    let width = max(2, (rawW / 2) * 2)
    let height = max(2, (rawH / 2) * 2)

    DispatchQueue.global(qos: .userInitiated).async {
      let outUrl = URL(fileURLWithPath: outputPath)
      try? FileManager.default.removeItem(at: outUrl)
      do {
        let writer = try AVAssetWriter(outputURL: outUrl, fileType: .mp4)
        let settings: [String: Any] = [
          AVVideoCodecKey: AVVideoCodecType.h264,
          AVVideoWidthKey: width,
          AVVideoHeightKey: height,
          AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 3_200_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
          ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attrs: [String: Any] = [
          kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
          kCVPixelBufferWidthKey as String: width,
          kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
          assetWriterInput: input,
          sourcePixelBufferAttributes: attrs
        )
        guard writer.canAdd(input) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let frameDuration = CMTime(value: 1, timescale: max(1, fps))
        for (idx, path) in framePaths.enumerated() {
          var shouldStop = false
          autoreleasepool {
            var waitTicks = 0
            while !input.isReadyForMoreMediaData && writer.status == .writing && waitTicks < 400 {
              Thread.sleep(forTimeInterval: 0.005)
              waitTicks += 1
            }
            if writer.status != .writing {
              shouldStop = true
              return
            }
            guard let img = UIImage(contentsOfFile: path)?.cgImage,
                  let pool = adaptor.pixelBufferPool else { return }
            var bufferOpt: CVPixelBuffer?
            let status = CVPixelBufferPoolCreatePixelBuffer(
              kCFAllocatorDefault,
              pool,
              &bufferOpt
            )
            guard status == kCVReturnSuccess, let pb = bufferOpt else { return }
            CVPixelBufferLockBaseAddress(pb, [])
            if let base = CVPixelBufferGetBaseAddress(pb),
               let ctx = CGContext(
                 data: base,
                 width: width,
                 height: height,
                 bitsPerComponent: 8,
                 bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                 space: CGColorSpaceCreateDeviceRGB(),
                 bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
               ) {
              ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            let pts = CMTimeMultiply(frameDuration, multiplier: Int32(idx))
            adaptor.append(pb, withPresentationTime: pts)
          }
          if shouldStop { break }
        }

        input.markAsFinished()
        writer.finishWriting {
          DispatchQueue.main.async {
            if writer.status == .completed {
              result(outputPath)
            } else {
              result(nil)
            }
          }
        }
      } catch {
        DispatchQueue.main.async { result(nil) }
      }
    }
  }

  private func handleAudioCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "startAmbient":
      let mode = (args?["mode"] as? String) ?? "rain"
      let volume = (args?["volume"] as? NSNumber)?.doubleValue ?? 0.55
      DotaroAudioEngine.shared.startAmbient(mode: mode, volume: volume)
      result(true)

    case "setAmbientVolume":
      let volume = (args?["volume"] as? NSNumber)?.doubleValue ?? 0.55
      DotaroAudioEngine.shared.setAmbientVolume(volume)
      result(true)

    case "stopAmbient":
      DotaroAudioEngine.shared.stopAmbient()
      result(true)

    case "playStream":
      guard let url = args?["url"] as? String else {
        result(false)
        return
      }
      let title = (args?["title"] as? String) ?? "Dotaro Radio"
      let artist = (args?["artist"] as? String) ?? "Dotaro Focus Studio"
      let artworkUrl = args?["artworkUrl"] as? String
      let durationSeconds = (args?["durationSeconds"] as? NSNumber)?.doubleValue ?? 0.0
      let hasQueue = (args?["hasQueue"] as? Bool) ?? false
      let authHeader = args?["authHeader"] as? String
      let volume = (args?["volume"] as? NSNumber)?.doubleValue ?? 0.72
      result(
        DotaroAudioEngine.shared.playStream(
          urlString: url,
          title: title,
          artist: artist,
          artworkUrl: artworkUrl,
          durationSeconds: durationSeconds,
          hasQueue: hasQueue,
          authHeader: authHeader,
          volume: volume
        )
      )

    case "pauseStream":
      DotaroAudioEngine.shared.pauseStream()
      result(true)

    case "resumeStream":
      DotaroAudioEngine.shared.resumeStream()
      result(true)

    case "seekStream":
      let seconds = (args?["seconds"] as? NSNumber)?.doubleValue ?? 0.0
      DotaroAudioEngine.shared.seekStream(seconds: seconds)
      result(true)

    case "setStreamVolume":
      let volume = (args?["volume"] as? NSNumber)?.doubleValue ?? 0.72
      DotaroAudioEngine.shared.setStreamVolume(volume)
      result(true)

    case "stopStream":
      DotaroAudioEngine.shared.stopStream()
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleWidgetSyncCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "saveSnapshot":
      guard let args = call.arguments as? [String: Any],
            let json = args["json"] as? String else {
        result(false)
        return
      }
      let saved = DotaroSharedStore.saveSnapshotJson(json)
      #if canImport(WidgetKit)
      if #available(iOS 14.0, *) {
        WidgetCenter.shared.reloadAllTimelines()
      }
      #endif
      result(saved)

    case "resolvedAppGroup":
      result(DotaroSharedStore.resolveAppGroupId())

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleLiveActivityCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "drainPendingNativeActions" {
      var payload: [String: Any] = [
        "toggledRoutineIds": DotaroSharedStore.drainPendingToggledRoutines(),
        "siriInboxTitles": DotaroSharedStore.drainPendingSiriInbox(),
        "waterTaps": DotaroSharedStore.drainPendingWaterTaps(),
        "proteinTaps": DotaroSharedStore.drainPendingProteinTaps()
      ]
      if let mins = DotaroSharedStore.consumePendingStartFocus() {
        payload["startFocusMinutes"] = mins
      }
      if let moodKey = DotaroSharedStore.drainPendingMoodKey() {
        payload["loggedMoodKey"] = moodKey
      }
      if DotaroSharedStore.consumePendingStartMorningRun() {
        payload["startMorningRun"] = true
      }
      if let sleepAction = DotaroSharedStore.drainSleepCheckAction() {
        payload["sleepCheckAction"] = sleepAction
      }
      if let sleepActionMs = DotaroSharedStore.drainSleepCheckActionTimestampMs() {
        payload["sleepCheckActionEpochMs"] = sleepActionMs
      }
      if let deepLink = DotaroSharedStore.drainPendingDeepLink() {
        payload["deepLink"] = deepLink
      }
      result(payload)
      return
    }

    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      switch call.method {
      case "isSupported":
        result(ActivityAuthorizationInfo().areActivitiesEnabled)

      case "startOrUpdate":
        guard let args = call.arguments as? [String: Any] else {
          result(false)
          return
        }
        let title = (args["title"] as? String) ?? "Dotaro Focus"
        let badge = (args["badge"] as? String) ?? "DEEP FOCUS"
        let accent = (args["accent"] as? String) ?? "terracotta"
        let kind = (args["kind"] as? String) ?? "focus"
        let startEpochMs = (args["startEpochMs"] as? NSNumber)?.doubleValue
          ?? (Date().timeIntervalSince1970 * 1000.0)
        let endEpochMs = (args["endEpochMs"] as? NSNumber)?.doubleValue
          ?? (Date().addingTimeInterval(1500).timeIntervalSince1970 * 1000.0)
        let isPaused = (args["isPaused"] as? Bool) ?? false
        let pausedRemainingSeconds = (args["pausedRemainingSeconds"] as? NSNumber)?.intValue ?? 0

        let state = DotaroActivityAttributes.ContentState(
          title: title,
          badge: badge,
          accent: accent,
          kind: kind,
          startEpochMs: startEpochMs,
          endEpochMs: endEpochMs,
          isPaused: isPaused,
          pausedRemainingSeconds: pausedRemainingSeconds
        )

        let staleDate = isPaused
          ? Date().addingTimeInterval(3600)
          : Date(timeIntervalSince1970: endEpochMs / 1000.0).addingTimeInterval(60)
        let content = ActivityContent(state: state, staleDate: staleDate)

        enqueueActivityWork {
          if let existing = Activity<DotaroActivityAttributes>.activities.first {
            await existing.update(content)
            DispatchQueue.main.async { result(true) }
          } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
              let attrs = DotaroActivityAttributes(activityId: kind)
              _ = try Activity<DotaroActivityAttributes>.request(
                attributes: attrs,
                content: content,
                pushType: nil
              )
              DispatchQueue.main.async { result(true) }
            } catch {
              DispatchQueue.main.async { result(false) }
            }
          } else {
            DispatchQueue.main.async { result(false) }
          }
        }

      case "endKinds":
        let kinds = Set((call.arguments as? [String: Any])?["kinds"] as? [String] ?? [])
        enqueueActivityWork {
          for activity in Activity<DotaroActivityAttributes>.activities {
            if kinds.isEmpty || kinds.contains(activity.content.state.kind) {
              await activity.end(nil, dismissalPolicy: .immediate)
            }
          }
          DispatchQueue.main.async { result(true) }
        }

      case "endAll":
        enqueueActivityWork {
          for activity in Activity<DotaroActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
          }
          DispatchQueue.main.async { result(true) }
        }

      default:
        result(FlutterMethodNotImplemented)
      }
      return
    }
    #endif

    if call.method == "isSupported" {
      result(false)
    } else {
      result(true)
    }
  }
}
