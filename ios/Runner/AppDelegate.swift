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

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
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

      let widgetChannel = FlutterMethodChannel(
        name: "app.dotaro/widget_sync",
        binaryMessenger: registrar.messenger()
      )
      widgetChannel.setMethodCallHandler { [weak self] call, result in
        self?.handleWidgetSyncCall(call: call, result: result)
      }
      self.widgetSyncChannel = widgetChannel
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

        Task {
          if let existing = Activity<DotaroActivityAttributes>.activities.first {
            await existing.update(content)
            result(true)
          } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
              let attrs = DotaroActivityAttributes(activityId: kind)
              _ = try Activity<DotaroActivityAttributes>.request(
                attributes: attrs,
                content: content,
                pushType: nil
              )
              result(true)
            } catch {
              result(false)
            }
          } else {
            result(false)
          }
        }

      case "endAll":
        Task {
          for activity in Activity<DotaroActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
          }
          result(true)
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
