import ActivityKit
import SwiftUI
import WidgetKit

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
    default:
      return "flame.fill"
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

          if context.state.isPaused {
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
            Text(timerInterval: range, countsDown: true)
              .font(.system(size: 21, weight: .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.white)
              .multilineTextAlignment(.trailing)
              .frame(minWidth: 62, alignment: .trailing)
          }
        }

        if !context.state.isPaused {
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
          if context.state.isPaused {
            Text(DotaroIslandTheme.formatSeconds(context.state.pausedRemainingSeconds))
              .font(.system(size: 16, weight: .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.white.opacity(0.8))
          } else {
            Text(timerInterval: range, countsDown: true)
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
            if context.state.isPaused {
              Text("Paused · tap to resume in Dotaro")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
            } else {
              ProgressView(timerInterval: range, countsDown: true) {
                EmptyView()
              } currentValueLabel: {
                EmptyView()
              }
              .tint(accent)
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
        if context.state.isPaused {
          Text(DotaroIslandTheme.formatSeconds(context.state.pausedRemainingSeconds))
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.82))
            .frame(minWidth: 42, alignment: .trailing)
        } else {
          Text(timerInterval: range, countsDown: true)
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
  }
}
