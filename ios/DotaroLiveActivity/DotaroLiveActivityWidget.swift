import ActivityKit
import SwiftUI
import WidgetKit

#if canImport(AppIntents)
import AppIntents
#endif

@available(iOS 16.2, *)
private struct DotaroIslandTheme {
  static func color(for accent: String) -> Color {
    switch accent {
    case "sage":
      return Color(red: 0.34, green: 0.71, blue: 0.55)
    case "indigo":
      return Color(red: 0.50, green: 0.46, blue: 0.88)
    case "amber":
      return Color(red: 0.90, green: 0.67, blue: 0.30)
    case "teal":
      return Color(red: 0.14, green: 0.61, blue: 0.70)
    default: // terracotta
      return Color(red: 0.90, green: 0.42, blue: 0.35)
    }
  }

  static func symbol(for kind: String, badge: String) -> String {
    if badge.uppercased().contains("RECHARGE") || badge.uppercased().contains("BREAK") {
      return "leaf.fill"
    }
    switch kind {
    case "routine":
      return "sparkles"
    case "pinned":
      return "hourglass"
    case "gym_rest":
      return "dumbbell.fill"
    case "hiit":
      return "bolt.heart.fill"
    case "run":
      return "figure.run"
    case "sleep_check":
      return "moon.zzz.fill"
    case "sleep_active":
      return "moon.stars.fill"
    case "bill":
      return "creditcard.fill"
    case "birthday":
      return "gift.fill"
    case "hydration":
      return "drop.fill"
    case "sleep_watch":
      return "bed.double.fill"
    case "study":
      return "book.fill"
    case "countdown":
      return "flag.fill"
    case "sidestore":
      return "arrow.triangle.2.circlepath"
    case "alert":
      return "bell.badge.fill"
    default:
      return "flame.fill"
    }
  }

  static func isStaticAlertKind(_ kind: String) -> Bool {
    switch kind {
    case "alert", "bill", "birthday", "hydration", "sleep_watch", "study", "countdown", "sidestore":
      return true
    default:
      return false
    }
  }

  static func alertPillLabel(for kind: String) -> String {
    switch kind {
    case "bill":
      return "DUE"
    case "birthday":
      return "BDAY"
    case "hydration":
      return "SIP"
    case "sleep_watch":
      return "REST"
    case "study":
      return "STUDY"
    case "countdown":
      return "D-DAY"
    case "sidestore":
      return "REFRESH"
    default:
      return "NOW"
    }
  }

  static func formatSeconds(_ secs: Int) -> String {
    let clamped = max(0, secs)
    let m = clamped / 60
    let s = clamped % 60
    return String(format: "%02d:%02d", m, s)
  }

  static func interval(for state: DotaroActivityAttributes.ContentState) -> ClosedRange<Date> {
    let start = Date(timeIntervalSince1970: state.startEpochMs / 1000.0)
    let end = Date(timeIntervalSince1970: state.endEpochMs / 1000.0)
    if end > start {
      return start...end
    }
    return Date()...Date().addingTimeInterval(60)
  }
}

@available(iOS 16.2, *)
struct DotaroLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: DotaroActivityAttributes.self) { context in
      // Lock Screen & StandBy Warm Espresso Clay Card
      let accent = DotaroIslandTheme.color(for: context.state.accent)
      let icon = DotaroIslandTheme.symbol(for: context.state.kind, badge: context.state.badge)
      let range = DotaroIslandTheme.interval(for: context.state)
      let countsDown = context.state.kind != "run" && context.state.kind != "sleep_active"
      let isSleepCheck = context.state.kind == "sleep_check"
      let isSleepActive = context.state.kind == "sleep_active"
      let isAlertBanner = DotaroIslandTheme.isStaticAlertKind(context.state.kind)

      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 10) {
          ZStack {
            Circle()
              .fill(accent.opacity(0.22))
              .frame(width: 34, height: 34)
            Image(systemName: icon)
              .font(.system(size: 15, weight: .bold))
              .foregroundStyle(accent)
          }

          VStack(alignment: .leading, spacing: 2) {
            Text(context.state.badge.uppercased())
              .font(.system(size: 10, weight: .heavy, design: .rounded))
              .tracking(0.8)
              .foregroundStyle(accent)
            Text(context.state.title)
              .font(.system(size: 15, weight: .bold, design: .rounded))
              .foregroundStyle(.white)
              .lineLimit(1)
          }

          Spacer(minLength: 8)

          if isAlertBanner {
            Text(DotaroIslandTheme.alertPillLabel(for: context.state.kind))
              .font(.system(size: 12, weight: .heavy, design: .rounded))
              .foregroundStyle(accent)
              .padding(.horizontal, 10)
              .padding(.vertical, 5)
              .background(accent.opacity(0.20), in: Capsule())
          } else if context.state.isPaused {
            VStack(alignment: .trailing, spacing: 1) {
              Text(DotaroIslandTheme.formatSeconds(context.state.pausedRemainingSeconds))
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.82))
              Text("PAUSED")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
            }
          } else {
            Text(timerInterval: range, countsDown: countsDown)
              .font(.system(size: 21, weight: .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.white)
              .multilineTextAlignment(.trailing)
              .frame(minWidth: 62, alignment: .trailing)
          }
        }

        if isSleepCheck {
          HStack(spacing: 10) {
            Text("Ignore to auto-track sleep")
              .font(.system(size: 11, weight: .medium, design: .rounded))
              .foregroundStyle(.white.opacity(0.68))
              .lineLimit(1)
            Spacer(minLength: 4)
            #if canImport(AppIntents)
            if #available(iOS 17.0, *) {
              Button(intent: CancelSleepCheckIntent()) {
                Text("I'm Still Awake")
                  .font(.system(size: 12, weight: .bold, design: .rounded))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 7)
                  .background(Color.white.opacity(0.18), in: Capsule())
              }
              .buttonStyle(.plain)
            }
            #endif
          }
        } else if isSleepActive {
          HStack(spacing: 10) {
            Text("Counting sleep calmly")
              .font(.system(size: 11, weight: .medium, design: .rounded))
              .foregroundStyle(.white.opacity(0.70))
              .lineLimit(1)
            Spacer(minLength: 4)
            #if canImport(AppIntents)
            if #available(iOS 17.0, *) {
              Button(intent: WakeUpSleepIntent()) {
                Text("Good Morning · Wake Up")
                  .font(.system(size: 11.5, weight: .bold, design: .rounded))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 7)
                  .background(accent, in: Capsule())
              }
              .buttonStyle(.plain)
            }
            #endif
          }
        } else if isAlertBanner {
          HStack(spacing: 8) {
            Text("Tap to open in Dotaro")
              .font(.system(size: 11, weight: .medium, design: .rounded))
              .foregroundStyle(.white.opacity(0.7))
            Spacer()
            #if canImport(AppIntents)
            if #available(iOS 17.0, *) {
              Button(intent: DismissIslandAlertIntent()) {
                Text("Got It")
                  .font(.system(size: 11.5, weight: .bold, design: .rounded))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 6)
                  .background(accent, in: Capsule())
              }
              .buttonStyle(.plain)
            }
            #endif
          }
        } else if !context.state.isPaused && countsDown {
          ProgressView(timerInterval: range, countsDown: true) {
            EmptyView()
          } currentValueLabel: {
            EmptyView()
          }
          .tint(accent)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 14)
      .activityBackgroundTint(Color(red: 0.13, green: 0.10, blue: 0.09))
      .activitySystemActionForegroundColor(.white)
      .widgetURL(URL(string: "dotaro://\(context.state.kind)"))

    } dynamicIsland: { context in
      let accent = DotaroIslandTheme.color(for: context.state.accent)
      let icon = DotaroIslandTheme.symbol(for: context.state.kind, badge: context.state.badge)
      let range = DotaroIslandTheme.interval(for: context.state)
      let countsDown = context.state.kind != "run" && context.state.kind != "sleep_active"
      let isSleepCheck = context.state.kind == "sleep_check"
      let isSleepActive = context.state.kind == "sleep_active"
      let isAlertBanner = DotaroIslandTheme.isStaticAlertKind(context.state.kind)

      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 6) {
            Image(systemName: icon)
              .font(.system(size: 13, weight: .bold))
              .foregroundStyle(accent)
            Text(context.state.badge.uppercased())
              .font(.system(size: 11, weight: .heavy, design: .rounded))
              .tracking(0.5)
              .foregroundStyle(accent)
              .lineLimit(1)
          }
        }

        DynamicIslandExpandedRegion(.trailing) {
          if isAlertBanner {
            Text(DotaroIslandTheme.alertPillLabel(for: context.state.kind))
              .font(.system(size: 11.5, weight: .heavy, design: .rounded))
              .foregroundStyle(accent)
              .padding(.horizontal, 9)
              .padding(.vertical, 4)
              .background(accent.opacity(0.20), in: Capsule())
          } else if context.state.isPaused {
            Text(DotaroIslandTheme.formatSeconds(context.state.pausedRemainingSeconds))
              .font(.system(size: 16, weight: .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.white.opacity(0.8))
          } else {
            Text(timerInterval: range, countsDown: countsDown)
              .font(.system(size: 17, weight: .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.white)
              .multilineTextAlignment(.trailing)
              .frame(minWidth: 52, alignment: .trailing)
          }
        }

        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: 7) {
            Text(context.state.title)
              .font(.system(size: 14, weight: .semibold, design: .rounded))
              .foregroundStyle(.white)
              .lineLimit(1)
            if isSleepCheck {
              HStack(spacing: 8) {
                Text("Auto-tracks if ignored")
                  .font(.system(size: 11, weight: .medium, design: .rounded))
                  .foregroundStyle(.white.opacity(0.65))
                  .lineLimit(1)
                Spacer(minLength: 4)
                #if canImport(AppIntents)
                if #available(iOS 17.0, *) {
                  Button(intent: CancelSleepCheckIntent()) {
                    Text("I'm Still Awake")
                      .font(.system(size: 11.5, weight: .bold, design: .rounded))
                      .foregroundStyle(.white)
                      .padding(.horizontal, 12)
                      .padding(.vertical, 6)
                      .background(Color.white.opacity(0.18), in: Capsule())
                  }
                  .buttonStyle(.plain)
                }
                #endif
              }
            } else if isSleepActive {
              HStack(spacing: 8) {
                Text("Counting calmly")
                  .font(.system(size: 11, weight: .medium, design: .rounded))
                  .foregroundStyle(.white.opacity(0.68))
                  .lineLimit(1)
                Spacer(minLength: 4)
                #if canImport(AppIntents)
                if #available(iOS 17.0, *) {
                  Button(intent: WakeUpSleepIntent()) {
                    Text("Wake Up")
                      .font(.system(size: 11.5, weight: .bold, design: .rounded))
                      .foregroundStyle(.white)
                      .padding(.horizontal, 14)
                      .padding(.vertical, 6)
                      .background(accent, in: Capsule())
                  }
                  .buttonStyle(.plain)
                }
                #endif
              }
            } else if isAlertBanner {
              HStack(spacing: 8) {
                Text("Dotaro Dynamic Island Alert")
                  .font(.system(size: 11, weight: .medium, design: .rounded))
                  .foregroundStyle(.white.opacity(0.68))
                Spacer()
                #if canImport(AppIntents)
                if #available(iOS 17.0, *) {
                  Button(intent: DismissIslandAlertIntent()) {
                    Text("Got It")
                      .font(.system(size: 11, weight: .bold, design: .rounded))
                      .foregroundStyle(.white)
                      .padding(.horizontal, 12)
                      .padding(.vertical, 5)
                      .background(accent, in: Capsule())
                  }
                  .buttonStyle(.plain)
                }
                #endif
              }
            } else if context.state.isPaused {
              Text("Paused · tap to resume in Dotaro")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
            } else if countsDown {
              ProgressView(timerInterval: range, countsDown: true) {
                EmptyView()
              } currentValueLabel: {
                EmptyView()
              }
              .tint(accent)
            } else {
              Text(context.state.kind == "sleep_active" ? "Counting sleep calmly until you wake" : "Recording GPS track in background")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(accent)
            }
          }
          .padding(.top, 2)
        }
      } compactLeading: {
        Image(systemName: icon)
          .font(.system(size: 13, weight: .bold))
          .foregroundStyle(accent)
          .padding(.leading, 2)
      } compactTrailing: {
        if isAlertBanner {
          Text(DotaroIslandTheme.alertPillLabel(for: context.state.kind))
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(accent)
            .padding(.horizontal, 4)
        } else if context.state.isPaused {
          Text(DotaroIslandTheme.formatSeconds(context.state.pausedRemainingSeconds))
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.82))
            .frame(minWidth: 42, alignment: .trailing)
        } else {
          Text(timerInterval: range, countsDown: countsDown)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(accent)
            .multilineTextAlignment(.trailing)
            .frame(minWidth: 44, alignment: .trailing)
        }
      } minimal: {
        Image(systemName: icon)
          .font(.system(size: 12, weight: .bold))
          .foregroundStyle(accent)
      }
      .widgetURL(URL(string: "dotaro://\(context.state.kind)"))
      .keylineTint(accent)
    }
  }
}

@main
@available(iOS 16.2, *)
struct DotaroLiveActivityBundle: WidgetBundle {
  var body: some Widget {
    DotaroLiveActivityWidget()
    DotaroTodayWidget()
    DotaroCountdownWidget()
    DotaroChecklistWidget()
    DotaroDailyRingWidget()
    DotaroFuelWidget()
    DotaroFitnessWidget()
    DotaroMindWidget()
    DotaroVaultWidget()
  }
}
