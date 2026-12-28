import SwiftUI
import WidgetKit

#if canImport(ActivityKit)
import ActivityKit
#endif

#if canImport(AppIntents)
import AppIntents
#endif

#if canImport(AppIntents)
@available(iOS 17.0, *)
struct ToggleRoutineIntent: AppIntent {
  static var title: LocalizedStringResource = "Toggle Daily Routine"
  static var description = IntentDescription("Checks off or unchecks a Dotaro routine directly from your Home Screen.")

  @Parameter(title: "Routine ID")
  var routineId: String

  init() {
    self.routineId = ""
  }

  init(routineId: String) {
    self.routineId = routineId
  }

  func perform() async throws -> some IntentResult {
    DotaroSharedStore.enqueueToggledRoutine(id: routineId)
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}

@available(iOS 17.0, *)
struct LogWaterWidgetIntent: AppIntent {
  static var title: LocalizedStringResource = "Log 250ml Water"
  static var description = IntentDescription("Logs a glass of water directly from the Dotaro Fuel widget.")

  func perform() async throws -> some IntentResult {
    DotaroSharedStore.enqueueWaterTap()
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}

@available(iOS 17.0, *)
struct LogProteinWidgetIntent: AppIntent {
  static var title: LocalizedStringResource = "Log 25g Protein"
  static var description = IntentDescription("Logs 25g protein directly from the Dotaro Fuel widget.")

  func perform() async throws -> some IntentResult {
    DotaroSharedStore.enqueueProteinTap()
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}

@available(iOS 17.0, *)
struct LogMoodWidgetIntent: AppIntent {
  static var title: LocalizedStringResource = "Log Mood Bead"
  static var description = IntentDescription("Logs today's ceramic mood bead directly from the Dotaro Mind widget.")

  @Parameter(title: "Mood Key")
  var moodKey: String

  @Parameter(title: "Mood Label")
  var moodLabel: String

  init() {
    self.moodKey = "calm"
    self.moodLabel = "Calm"
  }

  init(moodKey: String, moodLabel: String) {
    self.moodKey = moodKey
    self.moodLabel = moodLabel
  }

  func perform() async throws -> some IntentResult {
    DotaroSharedStore.enqueueMoodLog(moodKey: moodKey, moodLabel: moodLabel)
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}

@available(iOS 17.0, *)
struct CancelSleepCheckIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "I'm Still Awake"
  static var description = IntentDescription("Cancels Dotaro's Dynamic Island sleep check-in when you are still awake.")

  func perform() async throws -> some IntentResult {
    DotaroSharedStore.setSleepCheckAction("cancelled")
    #if canImport(ActivityKit)
    for activity in Activity<DotaroActivityAttributes>.activities {
      if activity.content.state.kind == "sleep_check" || activity.content.state.kind == "sleep_active" {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
    #endif
    return .result()
  }
}

@available(iOS 17.0, *)
struct WakeUpSleepIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Good Morning · Wake Up"
  static var description = IntentDescription("Ends active sleep tracking and logs your sleep session in Dotaro.")

  func perform() async throws -> some IntentResult {
    DotaroSharedStore.setSleepCheckAction("wake_up")
    #if canImport(ActivityKit)
    for activity in Activity<DotaroActivityAttributes>.activities {
      if activity.content.state.kind == "sleep_check" || activity.content.state.kind == "sleep_active" {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
    #endif
    return .result()
  }
}

@available(iOS 17.0, *)
struct DismissIslandAlertIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Dismiss Dotaro Alert"
  static var description = IntentDescription("Dismisses an active Dotaro reminder banner from the Dynamic Island.")

  func perform() async throws -> some IntentResult {
    #if canImport(ActivityKit)
    let alertKinds: Set<String> = [
      "alert", "bill", "birthday", "hydration", "sleep_watch", "study", "countdown", "sidestore"
    ]
    for activity in Activity<DotaroActivityAttributes>.activities {
      if alertKinds.contains(activity.content.state.kind) {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
    #endif
    return .result()
  }
}
#endif

// MARK: - Shared Timeline Entry & Provider

@available(iOS 16.2, *)
struct DotaroWidgetEntry: TimelineEntry {
  let date: Date
  let snapshot: DotaroWidgetSnapshot
}

@available(iOS 16.2, *)
struct DotaroTimelineProvider: TimelineProvider {
  func placeholder(in context: Context) -> DotaroWidgetEntry {
    DotaroWidgetEntry(date: Date(), snapshot: .placeholder)
  }

  func getSnapshot(in context: Context, completion: @escaping (DotaroWidgetEntry) -> Void) {
    completion(DotaroWidgetEntry(date: Date(), snapshot: DotaroSharedStore.loadSnapshot()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DotaroWidgetEntry>) -> Void) {
    let now = Date()
    let snap = DotaroSharedStore.loadSnapshot()
    let entry = DotaroWidgetEntry(date: now, snapshot: snap)

    // Schedule next automatic refresh at the earlier of: 30 min, next midnight,
    // or right when the top deadline transitions (<24h or Overdue).
    var nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
    if let tomorrow = Calendar.current.nextDate(
      after: now,
      matching: DateComponents(hour: 0, minute: 1),
      matchingPolicy: .nextTime
    ), tomorrow < nextRefresh {
      nextRefresh = tomorrow
    }
    if snap.topDeadlineDueEpochMs > 0 {
      let due = Date(timeIntervalSince1970: snap.topDeadlineDueEpochMs / 1000.0)
      if due > now && due < nextRefresh {
        nextRefresh = due.addingTimeInterval(2)
      }
      let chronoStart = due.addingTimeInterval(-86400)
      if chronoStart > now && chronoStart < nextRefresh {
        nextRefresh = chronoStart.addingTimeInterval(2)
      }
    }

    completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
  }
}

// MARK: - Adaptive Warm Ceramic / Espresso Clay Styling

@available(iOS 16.2, *)
private struct DotaroPalette {
  let isDark: Bool

  var bgTop: Color {
    isDark ? Color(red: 0.13, green: 0.10, blue: 0.09) : Color(red: 0.973, green: 0.957, blue: 0.929)
  }
  var bgBottom: Color {
    isDark ? Color(red: 0.10, green: 0.08, blue: 0.07) : Color(red: 0.945, green: 0.922, blue: 0.886)
  }
  var surface: Color {
    isDark ? Color(red: 0.19, green: 0.15, blue: 0.14) : Color.white.opacity(0.84)
  }
  var textPrimary: Color {
    isDark ? Color(red: 0.96, green: 0.94, blue: 0.91) : Color(red: 0.18, green: 0.15, blue: 0.14)
  }
  var textMuted: Color {
    isDark ? Color(red: 0.68, green: 0.63, blue: 0.59) : Color(red: 0.46, green: 0.42, blue: 0.39)
  }
  var schedule: Color { Color(red: 0.35, green: 0.52, blue: 0.78) }
  var deadline: Color { Color(red: 0.86, green: 0.40, blue: 0.33) }
  var routine: Color { Color(red: 0.29, green: 0.66, blue: 0.50) }
  var accent: Color { Color(red: 0.51, green: 0.47, blue: 0.88) }
  var teal: Color { Color(red: 0.14, green: 0.61, blue: 0.70) }

  func color(forType type: String) -> Color {
    switch type {
    case "deadline": return deadline
    case "routine": return routine
    default: return schedule
    }
  }

  func moodColor(_ key: String) -> Color {
    switch key {
    case "radiant": return Color(red: 0.92, green: 0.72, blue: 0.35)
    case "calm": return Color(red: 0.18, green: 0.66, blue: 0.50)
    case "steady": return Color(red: 0.40, green: 0.38, blue: 0.91)
    case "foggy": return Color(red: 0.58, green: 0.58, blue: 0.67)
    case "drained": return Color(red: 0.93, green: 0.39, blue: 0.33)
    default: return Color.gray.opacity(0.28)
    }
  }
}

@available(iOS 16.2, *)
private extension View {
  @ViewBuilder
  func dotaroWidgetBackground<V: View>(@ViewBuilder _ bg: () -> V) -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(for: .widget) { bg() }
    } else {
      background(bg())
    }
  }

  @ViewBuilder
  func dotaroNumericTransition() -> some View {
    if #available(iOS 17.0, *) {
      contentTransition(.numericText())
    } else {
      self
    }
  }
}

@available(iOS 16.2, *)
private func liveCountdownRange(dueEpochMs: Double, now: Date) -> ClosedRange<Date>? {
  guard dueEpochMs > 0 else { return nil }
  let due = Date(timeIntervalSince1970: dueEpochMs / 1000.0)
  let remaining = due.timeIntervalSince(now)
  guard remaining > 60 && remaining <= 86400 else { return nil }
  return now...due
}

// MARK: - 1. Today Overview & 4x4 Life OS Command Center (Small + Medium + Large + Lock Rectangular)

@available(iOS 16.2, *)
struct DotaroTodayWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    switch family {
    case .accessoryRectangular:
      lockRectangularView
    case .systemSmall:
      homeSmallView
    case .systemLarge:
      homeLargeCommandCenterView
    default:
      homeMediumView
    }
  }

  /// Info-dense Lock Screen Command Strip: progress bar + next up + hydration + bills!
  private var lockRectangularView: some View {
    let snap = entry.snapshot
    let total = max(snap.totalCount, 1)
    let ratio = snap.totalCount == 0 ? 1.0 : min(max(Double(snap.doneCount) / Double(total), 0.0), 1.0)
    let waterPct = Int(min(max(Double(snap.safeWaterMl) / Double(snap.safeWaterGoalMl), 0.0), 1.0) * 100)

    return VStack(alignment: .leading, spacing: 2.5) {
      HStack(spacing: 4) {
        Image(systemName: snap.nextUpType == "deadline" ? "hourglass" : "sun.max.fill")
          .font(.system(size: 10, weight: .bold))
        Text("DOTARO · \(snap.doneCount)/\(snap.totalCount)")
          .font(.system(size: 10, weight: .heavy, design: .rounded))
          .dotaroNumericTransition()
          .lineLimit(1)
        Spacer(minLength: 2)
        Image(systemName: "drop.fill")
          .font(.system(size: 8.5, weight: .bold))
        Text("\(waterPct)%")
          .font(.system(size: 9.5, weight: .bold, design: .rounded))
          .dotaroNumericTransition()
      }
      .widgetAccentable()

      Text(snap.nextUpTitle)
        .font(.system(size: 12.5, weight: .bold, design: .rounded))
        .lineLimit(1)

      Gauge(value: ratio) {
        EmptyView()
      }
      .gaugeStyle(.accessoryLinearCapacity)
      .tint(.primary)

      Text(snap.safeUnpaidBillsCount > 0 ? snap.safeNextBillSummary : snap.nextUpSubtitle)
        .font(.system(size: 10.5, weight: .medium, design: .rounded))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .dotaroWidgetBackground { Color.clear }
    .widgetURL(URL(string: "dotaro://today"))
  }

  private var homeSmallView: some View {
    let p = DotaroPalette(isDark: colorScheme == .dark)
    let snap = entry.snapshot
    let total = max(snap.totalCount, 1)
    let ratio = snap.totalCount == 0 ? 1.0 : min(max(Double(snap.doneCount) / Double(total), 0.0), 1.0)

    return VStack(alignment: .leading, spacing: 7) {
      HStack {
        Text("TODAY")
          .font(.system(size: 10, weight: .heavy, design: .rounded))
          .tracking(0.6)
          .foregroundStyle(p.schedule)
        Spacer()
        Text("\(snap.doneCount)/\(snap.totalCount)")
          .font(.system(size: 11, weight: .heavy, design: .rounded))
          .foregroundStyle(p.schedule)
          .dotaroNumericTransition()
      }

      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Capsule().fill(p.schedule.opacity(p.isDark ? 0.22 : 0.14))
          Capsule().fill(p.schedule).frame(width: max(6, geo.size.width * ratio))
        }
      }
      .frame(height: 5)

      Text(snap.nextUpTitle)
        .font(.system(size: 13.5, weight: .bold, design: .rounded))
        .foregroundStyle(p.textPrimary)
        .lineLimit(2)

      Text(snap.nextUpSubtitle)
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(p.textMuted)
        .lineLimit(1)

      Spacer(minLength: 0)

      HStack(spacing: 6) {
        Image(systemName: "drop.fill")
          .font(.system(size: 9.5, weight: .bold))
          .foregroundStyle(p.teal)
        Text("\(snap.safeWaterMl)ml")
          .font(.system(size: 10.5, weight: .bold, design: .rounded))
          .foregroundStyle(p.textMuted)
          .dotaroNumericTransition()
        Spacer()
        Text(String(format: "%.1fkm", snap.safeWeeklyRunKm))
          .font(.system(size: 10.5, weight: .bold, design: .rounded))
          .foregroundStyle(p.routine)
      }
    }
    .padding(14)
    .dotaroWidgetBackground {
      LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    .widgetURL(URL(string: "dotaro://today"))
  }

  private var homeMediumView: some View {
    let p = DotaroPalette(isDark: colorScheme == .dark)
    let snap = entry.snapshot

    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("DOTARO · \(snap.dateLabel.uppercased())")
          .font(.system(size: 10.5, weight: .heavy, design: .rounded))
          .tracking(0.6)
          .foregroundStyle(p.schedule)
          .lineLimit(1)

        Spacer(minLength: 6)

        Text(snap.summaryLine)
          .font(.system(size: 10.5, weight: .bold, design: .rounded))
          .foregroundStyle(p.schedule)
          .dotaroNumericTransition()
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(p.schedule.opacity(p.isDark ? 0.22 : 0.13), in: Capsule())
      }

      if snap.todayRows.isEmpty {
        Spacer(minLength: 0)
        VStack(alignment: .leading, spacing: 3) {
          Text(snap.nextUpTitle)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(p.textPrimary)
          Text(snap.nextUpSubtitle)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(p.textMuted)
        }
        Spacer(minLength: 0)
      } else {
        VStack(alignment: .leading, spacing: 5.5) {
          ForEach(snap.todayRows.prefix(4)) { row in
            HStack(spacing: 7) {
              Circle()
                .fill(p.color(forType: row.type))
                .frame(width: 6.5, height: 6.5)

              Text(row.title)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(row.done ? p.textMuted : p.textPrimary)
                .strikethrough(row.done)
                .lineLimit(1)

              Spacer(minLength: 6)

              Text(row.subtitle)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(p.textMuted)
                .lineLimit(1)
            }
          }
        }
      }
      Spacer(minLength: 0)
    }
    .padding(14)
    .dotaroWidgetBackground {
      LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    .widgetURL(URL(string: "dotaro://today"))
  }

  /// Large (4x4) Full Life OS Command Center Widget:
  /// Today's Flow + Interactive Routines + Fuel (+250ml) + Fitness/Sleep + Vault Bills + 7-Day Mood Beads!
  private var homeLargeCommandCenterView: some View {
    let p = DotaroPalette(isDark: colorScheme == .dark)
    let snap = entry.snapshot
    let waterRatio = min(max(Double(snap.safeWaterMl) / Double(snap.safeWaterGoalMl), 0.0), 1.0)

    return VStack(alignment: .leading, spacing: 10) {
      // Header bar
      HStack {
        HStack(spacing: 5) {
          Circle().fill(p.deadline).frame(width: 7, height: 7)
          Text("DOTARO · \(snap.dateLabel.uppercased())")
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(p.textPrimary)
        }
        Spacer()
        Text(snap.summaryLine)
          .font(.system(size: 10.5, weight: .bold, design: .rounded))
          .foregroundStyle(p.schedule)
          .dotaroNumericTransition()
          .padding(.horizontal, 9)
          .padding(.vertical, 3)
          .background(p.schedule.opacity(p.isDark ? 0.22 : 0.13), in: Capsule())
      }

      // Section 1: Today's Top Dots
      VStack(alignment: .leading, spacing: 5) {
        Text("TODAY'S FLOW")
          .font(.system(size: 9.5, weight: .heavy, design: .rounded))
          .tracking(0.7)
          .foregroundStyle(p.textMuted)

        if snap.todayRows.isEmpty {
          HStack(spacing: 6) {
            Circle().fill(p.routine).frame(width: 6, height: 6)
            Text("\(snap.nextUpTitle) · \(snap.nextUpSubtitle)")
              .font(.system(size: 12, weight: .semibold, design: .rounded))
              .foregroundStyle(p.textPrimary)
              .lineLimit(1)
          }
        } else {
          ForEach(snap.todayRows.prefix(4)) { row in
            HStack(spacing: 7) {
              Circle()
                .fill(p.color(forType: row.type))
                .frame(width: 6.5, height: 6.5)
              Text(row.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(row.done ? p.textMuted : p.textPrimary)
                .strikethrough(row.done)
                .lineLimit(1)
              Spacer(minLength: 4)
              Text(row.subtitle)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(p.textMuted)
                .lineLimit(1)
            }
          }
        }
      }
      .padding(10)
      .background(p.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

      // Section 2: Interactive Routine Quick-Check (up to 2 routines)
      if !snap.checklistRows.isEmpty {
        VStack(alignment: .leading, spacing: 5) {
          ForEach(snap.checklistRows.prefix(2)) { r in
            largeRoutineRow(r, palette: p)
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(p.routine.opacity(p.isDark ? 0.14 : 0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      }

      // Section 3: 2x2 Life OS Vitals Grid
      HStack(spacing: 8) {
        // Fuel tile + 1-tap +250ml button
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 4) {
            Image(systemName: "drop.fill")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(p.teal)
            Text("FUEL")
              .font(.system(size: 9.5, weight: .heavy, design: .rounded))
              .foregroundStyle(p.teal)
            Spacer()
            #if canImport(AppIntents)
            if #available(iOS 17.0, *) {
              Button(intent: LogWaterWidgetIntent()) {
                Text("+250")
                  .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 6)
                  .padding(.vertical, 2)
                  .background(p.teal, in: Capsule())
              }
              .buttonStyle(.plain)
            }
            #endif
          }
          Text("\(snap.safeWaterMl) / \(snap.safeWaterGoalMl)ml")
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(p.textPrimary)
            .dotaroNumericTransition()
            .lineLimit(1)
          GeometryReader { geo in
            ZStack(alignment: .leading) {
              Capsule().fill(p.teal.opacity(0.18))
              Capsule().fill(p.teal).frame(width: max(5, geo.size.width * waterRatio))
            }
          }
          .frame(height: 4.5)
          Text("Protein \(snap.safeProteinG)g · \(snap.safeCaffeineLabel)")
            .font(.system(size: 9.5, weight: .medium, design: .rounded))
            .foregroundStyle(p.textMuted)
            .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        // Fitness & Sleep tile
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 4) {
            Image(systemName: "figure.run")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(p.routine)
            Text("FITNESS & REST")
              .font(.system(size: 9.5, weight: .heavy, design: .rounded))
              .foregroundStyle(p.routine)
              .lineLimit(1)
          }
          Text(String(format: "%.1f km · %d sess", snap.safeWeeklyRunKm, snap.safeWeeklyWorkouts))
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(p.textPrimary)
            .dotaroNumericTransition()
            .lineLimit(1)
          Text("Next: \(snap.safeNextSplitName)")
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(p.textMuted)
            .lineLimit(1)
          Text(snap.safeLastSleepLabel)
            .font(.system(size: 9.5, weight: .medium, design: .rounded))
            .foregroundStyle(p.accent)
            .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      }

      // Bottom strip: Vault Bills + 7-Day Mood Beads
      HStack(spacing: 8) {
        HStack(spacing: 5) {
          Image(systemName: "creditcard.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(snap.safeUnpaidBillsCount > 0 ? p.deadline : p.routine)
          Text(snap.safeNextBillSummary)
            .font(.system(size: 10.5, weight: .bold, design: .rounded))
            .foregroundStyle(p.textPrimary)
            .lineLimit(1)
        }
        Spacer(minLength: 4)
        HStack(spacing: 4) {
          ForEach(Array(snap.safeMoodWeek.enumerated()), id: \.offset) { _, key in
            Circle()
              .fill(p.moodColor(key))
              .frame(width: 8, height: 8)
          }
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .background(p.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .padding(14)
    .dotaroWidgetBackground {
      LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    .widgetURL(URL(string: "dotaro://today"))
  }

  @ViewBuilder
  private func largeRoutineRow(_ r: DotaroWidgetRow, palette p: DotaroPalette) -> some View {
    let content = HStack(spacing: 7) {
      Image(systemName: r.done ? "checkmark.circle.fill" : "circle")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(p.routine)
      Text(r.title)
        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
        .foregroundStyle(r.done ? p.textMuted : p.textPrimary)
        .strikethrough(r.done)
        .lineLimit(1)
      Spacer(minLength: 4)
      Text(r.subtitle)
        .font(.system(size: 10, weight: .bold, design: .rounded))
        .foregroundStyle(p.routine)
        .lineLimit(1)
    }
    #if canImport(AppIntents)
    if #available(iOS 17.0, *) {
      Button(intent: ToggleRoutineIntent(routineId: r.id)) {
        content
      }
      .buttonStyle(.plain)
    } else {
      content
    }
    #else
    content
    #endif
  }
}

@available(iOS 16.2, *)
struct DotaroTodayWidget: Widget {
  let kind = "DotaroTodayWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroTodayWidgetView(entry: entry)
    }
    .configurationDisplayName("Dotaro Today & Command Center")
    .description("Today's flow, interactive routines, hydration, fitness, bills & mood — available in Small, Medium, Large 4×4, and Lock Screen.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
  }
}

// MARK: - 2. Live Deadline Countdown (Home Small + Lock Rectangular + Lock Inline)

@available(iOS 16.2, *)
struct DotaroCountdownWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    switch family {
    case .accessoryInline:
      lockInlineView
    case .accessoryRectangular:
      lockRectangularView
    default:
      homeSmallView
    }
  }

  private var lockInlineView: some View {
    let snap = entry.snapshot
    let liveRange = liveCountdownRange(dueEpochMs: snap.topDeadlineDueEpochMs, now: entry.date)
    return HStack(spacing: 4) {
      Image(systemName: "hourglass")
      if let range = liveRange {
        Text("\(snap.topDeadlineTitle) · ") + Text(timerInterval: range, countsDown: true)
      } else {
        Text("\(snap.topDeadlineTitle) · \(snap.topDeadlineCountdown)")
      }
    }
    .widgetURL(URL(string: "dotaro://today"))
  }

  /// Upgraded Lock Screen Deadline card with live ticking timer + linear urgency progress bar!
  private var lockRectangularView: some View {
    let snap = entry.snapshot
    let liveRange = liveCountdownRange(dueEpochMs: snap.topDeadlineDueEpochMs, now: entry.date)
    let progress = Double(min(max(snap.topDeadlineProgress, 0), 100)) / 100.0

    return VStack(alignment: .leading, spacing: 2.5) {
      HStack(spacing: 4) {
        Image(systemName: "hourglass")
          .font(.system(size: 10, weight: .bold))
        Text("DEADLINE · \(snap.topDeadlinePriority.uppercased())")
          .font(.system(size: 9.5, weight: .heavy, design: .rounded))
          .lineLimit(1)
      }
      .widgetAccentable()

      Text(snap.topDeadlineTitle)
        .font(.system(size: 12.5, weight: .bold, design: .rounded))
        .lineLimit(1)

      Gauge(value: progress) {
        EmptyView()
      }
      .gaugeStyle(.accessoryLinearCapacity)
      .tint(.primary)

      if let range = liveRange {
        Text(timerInterval: range, countsDown: true)
          .font(.system(size: 11.5, weight: .bold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(.secondary)
      } else {
        Text(snap.topDeadlineCountdown)
          .font(.system(size: 11, weight: .semibold, design: .rounded))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .dotaroWidgetBackground { Color.clear }
    .widgetURL(URL(string: "dotaro://today"))
  }

  private var homeSmallView: some View {
    let p = DotaroPalette(isDark: colorScheme == .dark)
    let snap = entry.snapshot
    let liveRange = liveCountdownRange(dueEpochMs: snap.topDeadlineDueEpochMs, now: entry.date)
    let progress = Double(min(max(snap.topDeadlineProgress, 0), 100)) / 100.0

    return VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 5) {
        Image(systemName: "hourglass")
          .font(.system(size: 11, weight: .bold))
          .foregroundStyle(p.deadline)
        Text(snap.topDeadlinePriority.uppercased())
          .font(.system(size: 10, weight: .heavy, design: .rounded))
          .tracking(0.6)
          .foregroundStyle(p.deadline)
          .lineLimit(1)
      }

      if let range = liveRange {
        Text(timerInterval: range, countsDown: true)
          .font(.system(size: 22, weight: .heavy, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(p.deadline)
          .minimumScaleFactor(0.7)
          .lineLimit(1)
      } else {
        Text(snap.topDeadlineCountdown)
          .font(.system(size: 20, weight: .heavy, design: .rounded))
          .foregroundStyle(p.deadline)
          .dotaroNumericTransition()
          .minimumScaleFactor(0.75)
          .lineLimit(1)
      }

      Text(snap.topDeadlineTitle)
        .font(.system(size: 12.5, weight: .bold, design: .rounded))
        .foregroundStyle(p.textPrimary)
        .lineLimit(2)

      Spacer(minLength: 0)

      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Capsule()
            .fill(p.deadline.opacity(p.isDark ? 0.22 : 0.16))
          Capsule()
            .fill(p.deadline)
            .frame(width: max(8, geo.size.width * progress))
        }
      }
      .frame(height: 6)
    }
    .padding(14)
    .dotaroWidgetBackground {
      LinearGradient(
        colors: [
          p.isDark ? Color(red: 0.19, green: 0.12, blue: 0.11) : Color(red: 0.99, green: 0.95, blue: 0.93),
          p.bgBottom
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
    }
    .widgetURL(URL(string: "dotaro://today"))
  }
}

@available(iOS 16.2, *)
struct DotaroCountdownWidget: Widget {
  let kind = "DotaroCountdownWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroCountdownWidgetView(entry: entry)
    }
    .configurationDisplayName("Deadline Countdown")
    .description("Live ticking countdown & urgency bar on your Home or Lock Screen.")
    .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
  }
}

// MARK: - 3. Daily Routines Checklist (Home Medium)

@available(iOS 16.2, *)
struct DotaroChecklistWidgetView: View {
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    let p = DotaroPalette(isDark: colorScheme == .dark)
    let snap = entry.snapshot

    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Image(systemName: "repeat")
          .font(.system(size: 11, weight: .bold))
          .foregroundStyle(p.routine)
        Text("DOTARO · DAILY ROUTINES")
          .font(.system(size: 10.5, weight: .heavy, design: .rounded))
          .tracking(0.6)
          .foregroundStyle(p.routine)
          .lineLimit(1)
        Spacer()
      }

      if snap.checklistRows.isEmpty {
        Spacer(minLength: 0)
        Text("No routines scheduled today.")
          .font(.system(size: 12.5, weight: .medium, design: .rounded))
          .foregroundStyle(p.textMuted)
        Spacer(minLength: 0)
      } else {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(snap.checklistRows.prefix(4)) { r in
            routineRowView(r, palette: p)
          }
        }
      }
      Spacer(minLength: 0)
    }
    .padding(14)
    .dotaroWidgetBackground {
      LinearGradient(
        colors: [
          p.isDark ? Color(red: 0.11, green: 0.17, blue: 0.14) : Color(red: 0.93, green: 0.97, blue: 0.95),
          p.bgBottom
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
    }
    .widgetURL(URL(string: "dotaro://today"))
  }

  @ViewBuilder
  private func routineRowView(_ r: DotaroWidgetRow, palette p: DotaroPalette) -> some View {
    let content = HStack(spacing: 8) {
      Image(systemName: r.done ? "checkmark.circle.fill" : "circle")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(p.routine)

      Text(r.title)
        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
        .foregroundStyle(r.done ? p.textMuted : p.textPrimary)
        .strikethrough(r.done)
        .lineLimit(1)

      Spacer(minLength: 6)

      Text(r.subtitle)
        .font(.system(size: 11, weight: .bold, design: .rounded))
        .foregroundStyle(p.routine)
        .lineLimit(1)
    }
    #if canImport(AppIntents)
    if #available(iOS 17.0, *) {
      Button(intent: ToggleRoutineIntent(routineId: r.id)) {
        content
      }
      .buttonStyle(.plain)
    } else {
      content
    }
    #else
    content
    #endif
  }
}

@available(iOS 16.2, *)
struct DotaroChecklistWidget: Widget {
  let kind = "DotaroChecklistWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroChecklistWidgetView(entry: entry)
    }
    .configurationDisplayName("Daily Routines")
    .description("Check off daily routines right from your Home Screen.")
    .supportedFamilies([.systemMedium])
  }
}

// MARK: - 4. Lock Screen Daily Ring & Inline Glance (Circular + Inline)

@available(iOS 16.2, *)
struct DotaroDailyRingWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: DotaroWidgetEntry

  var body: some View {
    let snap = entry.snapshot
    let total = max(snap.totalCount, 1)
    let ratio = snap.totalCount == 0 ? 1.0 : min(max(Double(snap.doneCount) / Double(total), 0.0), 1.0)

    switch family {
    case .accessoryInline:
      HStack(spacing: 4) {
        Image(systemName: snap.totalCount > 0 && snap.doneCount >= snap.totalCount ? "checkmark.circle.fill" : "circle.dashed")
        Text("\(snap.doneCount)/\(snap.totalCount) · \(snap.nextUpTitle)")
      }
      .widgetURL(URL(string: "dotaro://today"))

    default: // .accessoryCircular
      Gauge(value: ratio) {
        Text("Dotaro")
      } currentValueLabel: {
        VStack(spacing: -1) {
          Text("\(snap.doneCount)")
            .font(.system(size: 16, weight: .heavy, design: .rounded))
            .dotaroNumericTransition()
          Text("/\(snap.totalCount)")
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .foregroundStyle(.secondary)
        }
      }
      .gaugeStyle(.accessoryCircular)
      .widgetAccentable()
      .dotaroWidgetBackground { Color.clear }
      .widgetURL(URL(string: "dotaro://today"))
    }
  }
}

@available(iOS 16.2, *)
struct DotaroDailyRingWidget: Widget {
  let kind = "DotaroDailyRingWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroDailyRingWidgetView(entry: entry)
    }
    .configurationDisplayName("Daily Rhythm Ring")
    .description("Animated progress ring showing today's completed dots on your Lock Screen.")
    .supportedFamilies([.accessoryCircular, .accessoryInline])
  }
}

// MARK: - 5. Fuel Carafe & Caffeine Widget (Home Small/Medium + Lock Circular + Lock Rectangular)

@available(iOS 16.2, *)
struct DotaroFuelWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    let snap = entry.snapshot
    let ratio = min(max(Double(snap.safeWaterMl) / Double(snap.safeWaterGoalMl), 0.0), 1.0)
    let teal = Color(red: 0.14, green: 0.61, blue: 0.70)

    switch family {
    case .accessoryCircular:
      Gauge(value: ratio) {
        Image(systemName: "drop.fill")
      } currentValueLabel: {
        Text("\(Int(ratio * 100))%")
          .font(.system(size: 13, weight: .heavy, design: .rounded))
          .dotaroNumericTransition()
      }
      .gaugeStyle(.accessoryCircular)
      .widgetAccentable()
      .dotaroWidgetBackground { Color.clear }
      .widgetURL(URL(string: "dotaro://fuel"))

    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 2.5) {
        HStack(spacing: 4) {
          Image(systemName: "drop.fill")
            .font(.system(size: 10, weight: .bold))
          Text("FUEL · \(snap.safeWaterMl)/\(snap.safeWaterGoalMl)ml")
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .dotaroNumericTransition()
            .lineLimit(1)
        }
        .widgetAccentable()

        Gauge(value: ratio) {
          EmptyView()
        }
        .gaugeStyle(.accessoryLinearCapacity)
        .tint(.primary)

        Text("Protein \(snap.safeProteinG)/\(snap.safeProteinGoalG)g · \(snap.safeCaffeineLabel)")
          .font(.system(size: 10.5, weight: .medium, design: .rounded))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .dotaroWidgetBackground { Color.clear }
      .widgetURL(URL(string: "dotaro://fuel"))

    default:
      let p = DotaroPalette(isDark: colorScheme == .dark)
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Image(systemName: "drop.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(teal)
          Text("FUEL")
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(teal)
          Spacer()
          Text(snap.safeCaffeineLabel)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(p.textMuted)
            .lineLimit(1)
        }

        HStack(alignment: .firstTextBaseline, spacing: 4) {
          Text("\(snap.safeWaterMl)")
            .font(.system(size: 22, weight: .heavy, design: .rounded))
            .foregroundStyle(p.textPrimary)
            .dotaroNumericTransition()
          Text("/ \(snap.safeWaterGoalMl) ml")
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(p.textMuted)
        }

        GeometryReader { geo in
          ZStack(alignment: .leading) {
            Capsule().fill(teal.opacity(p.isDark ? 0.22 : 0.16))
            Capsule().fill(teal).frame(width: max(8, geo.size.width * ratio))
          }
        }
        .frame(height: 6)

        Text("Protein \(snap.safeProteinG) / \(snap.safeProteinGoalG)g")
          .font(.system(size: 11.5, weight: .semibold, design: .rounded))
          .foregroundStyle(p.textMuted)
          .dotaroNumericTransition()

        Spacer(minLength: 0)

        HStack(spacing: 6) {
          #if canImport(AppIntents)
          if #available(iOS 17.0, *) {
            Button(intent: LogWaterWidgetIntent()) {
              Text("+250ml")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(teal, in: Capsule())
            }
            .buttonStyle(.plain)

            if family == .systemMedium {
              Button(intent: LogProteinWidgetIntent()) {
                Text("+25g Protein")
                  .font(.system(size: 11, weight: .bold, design: .rounded))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 10)
                  .padding(.vertical, 5)
                  .background(p.routine, in: Capsule())
              }
              .buttonStyle(.plain)
            }
          }
          #endif
        }
      }
      .padding(14)
      .dotaroWidgetBackground {
        LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
      }
      .widgetURL(URL(string: "dotaro://fuel"))
    }
  }
}

@available(iOS 16.2, *)
struct DotaroFuelWidget: Widget {
  let kind = "DotaroFuelWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroFuelWidgetView(entry: entry)
    }
    .configurationDisplayName("Hydration & Fuel")
    .description("Log water or protein in 1 tap and check hydration + caffeine on Home or Lock Screen.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
  }
}

// MARK: - 6. Fitness & Morning Run Pulse Widget (Home Small/Medium + Lock Circular + Lock Rectangular)

@available(iOS 16.2, *)
struct DotaroFitnessWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    let snap = entry.snapshot
    let weeklyGoalKm = 20.0
    let kmRatio = min(max(snap.safeWeeklyRunKm / weeklyGoalKm, 0.0), 1.0)

    switch family {
    case .accessoryCircular:
      Gauge(value: kmRatio) {
        Image(systemName: "figure.run")
      } currentValueLabel: {
        VStack(spacing: -1) {
          Text(String(format: "%.1f", snap.safeWeeklyRunKm))
            .font(.system(size: 13.5, weight: .heavy, design: .rounded))
            .dotaroNumericTransition()
          Text("km")
            .font(.system(size: 8.5, weight: .bold, design: .rounded))
            .foregroundStyle(.secondary)
        }
      }
      .gaugeStyle(.accessoryCircular)
      .widgetAccentable()
      .dotaroWidgetBackground { Color.clear }
      .widgetURL(URL(string: "dotaro://run"))

    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 2.5) {
        HStack(spacing: 4) {
          Image(systemName: "figure.run")
            .font(.system(size: 10, weight: .bold))
          Text(String(format: "FITNESS · %.1f km · %d sess", snap.safeWeeklyRunKm, snap.safeWeeklyWorkouts))
            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
            .dotaroNumericTransition()
            .lineLimit(1)
        }
        .widgetAccentable()

        Text("Next: \(snap.safeNextSplitName)")
          .font(.system(size: 12.5, weight: .bold, design: .rounded))
          .lineLimit(1)

        Text(snap.safeLastSleepLabel)
          .font(.system(size: 10.5, weight: .medium, design: .rounded))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .dotaroWidgetBackground { Color.clear }
      .widgetURL(URL(string: "dotaro://fitness"))

    default:
      let p = DotaroPalette(isDark: colorScheme == .dark)
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 5) {
          Image(systemName: "figure.run")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(p.routine)
          Text("FITNESS STUDIO")
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(p.routine)
        }

        Text(String(format: "%.1f km", snap.safeWeeklyRunKm))
          .font(.system(size: 24, weight: .heavy, design: .rounded))
          .foregroundStyle(p.textPrimary)
          .dotaroNumericTransition()

        Text("\(snap.safeWeeklyWorkouts) sessions this week")
          .font(.system(size: 11.5, weight: .semibold, design: .rounded))
          .foregroundStyle(p.textMuted)
          .dotaroNumericTransition()

        Spacer(minLength: 0)

        HStack(spacing: 6) {
          Image(systemName: "dumbbell.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(p.schedule)
          Text("Next: \(snap.safeNextSplitName)")
            .font(.system(size: 11.5, weight: .bold, design: .rounded))
            .foregroundStyle(p.textPrimary)
            .lineLimit(1)
        }
        Text("\(snap.safeLatestPrSummary) · \(snap.safeLastSleepLabel)")
          .font(.system(size: 10.5, weight: .medium, design: .rounded))
          .foregroundStyle(p.textMuted)
          .lineLimit(1)
      }
      .padding(14)
      .dotaroWidgetBackground {
        LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
      }
      .widgetURL(URL(string: "dotaro://fitness"))
    }
  }
}

@available(iOS 16.2, *)
struct DotaroFitnessWidget: Widget {
  let kind = "DotaroFitnessWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroFitnessWidgetView(entry: entry)
    }
    .configurationDisplayName("Gym & Morning Run")
    .description("Weekly run km ring, workout count, next gym split & sleep on Home or Lock Screen.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
  }
}

// MARK: - 7. Mind Mood Beads & Kiln Widget (Interactive 1-Tap Mood)

@available(iOS 16.2, *)
struct DotaroMindWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    let p = DotaroPalette(isDark: colorScheme == .dark)
    let snap = entry.snapshot
    let moods: [(String, String)] = [
      ("radiant", "Radiant"),
      ("calm", "Calm"),
      ("steady", "Steady"),
      ("foggy", "Foggy"),
      ("drained", "Drained")
    ]

    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Image(systemName: "sparkles")
          .font(.system(size: 11, weight: .bold))
          .foregroundStyle(p.accent)
        Text("MIND · \(snap.safeClayDrops) CLAY")
          .font(.system(size: 10.5, weight: .heavy, design: .rounded))
          .tracking(0.6)
          .foregroundStyle(p.accent)
          .dotaroNumericTransition()
        Spacer()
        Text("\(snap.safeKilnCount)/6 Kiln")
          .font(.system(size: 10, weight: .bold, design: .rounded))
          .foregroundStyle(p.textMuted)
      }

      Text("Today: \(snap.safeTodayMood)")
        .font(.system(size: 14, weight: .bold, design: .rounded))
        .foregroundStyle(p.textPrimary)

      HStack(spacing: 6) {
        ForEach(Array(snap.safeMoodWeek.enumerated()), id: \.offset) { _, key in
          Circle()
            .fill(p.moodColor(key))
            .frame(width: 12, height: 12)
        }
      }

      Spacer(minLength: 0)

      #if canImport(AppIntents)
      if #available(iOS 17.0, *), family == .systemMedium {
        HStack(spacing: 6) {
          ForEach(moods, id: \.0) { item in
            Button(intent: LogMoodWidgetIntent(moodKey: item.0, moodLabel: item.1)) {
              Text(item.1)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(p.moodColor(item.0), in: Capsule())
            }
            .buttonStyle(.plain)
          }
        }
      }
      #endif
    }
    .padding(14)
    .dotaroWidgetBackground {
      LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    .widgetURL(URL(string: "dotaro://mind"))
  }
}

@available(iOS 16.2, *)
struct DotaroMindWidget: Widget {
  let kind = "DotaroMindWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroMindWidgetView(entry: entry)
    }
    .configurationDisplayName("Mind Beads & Kiln")
    .description("Log your mood bead in 1 tap and see your 7-day ceramic mosaic & Clay Drops.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - 8. Vault D-Day, Budget & Bills Widget (Home Small/Medium + Lock Rectangular)

@available(iOS 16.2, *)
struct DotaroVaultWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    let snap = entry.snapshot
    let budgetRatio = min(max(snap.safeTodaySpend / snap.safeDailyBudget, 0.0), 1.0)

    if family == .accessoryRectangular {
      VStack(alignment: .leading, spacing: 2.5) {
        HStack(spacing: 4) {
          Image(systemName: "wallet.pass.fill")
            .font(.system(size: 10, weight: .bold))
          Text(String(format: "VAULT · %@%.0f/%@%.0f", snap.safeCurrency, snap.safeTodaySpend, snap.safeCurrency, snap.safeDailyBudget))
            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
            .dotaroNumericTransition()
            .lineLimit(1)
        }
        .widgetAccentable()

        Gauge(value: budgetRatio) {
          EmptyView()
        }
        .gaugeStyle(.accessoryLinearCapacity)
        .tint(.primary)

        Text(snap.safeUnpaidBillsCount > 0 ? snap.safeNextBillSummary : "\(snap.safePinnedCountdownDays)d · \(snap.safePinnedCountdownTitle)")
          .font(.system(size: 11.5, weight: .bold, design: .rounded))
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .dotaroWidgetBackground { Color.clear }
      .widgetURL(URL(string: "dotaro://vault"))
    } else {
      let p = DotaroPalette(isDark: colorScheme == .dark)
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 5) {
          Image(systemName: "wallet.pass.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(p.schedule)
          Text("VAULT PULSE")
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(p.schedule)
        }

        Text("\(snap.safePinnedCountdownDays)d · \(snap.safePinnedCountdownTitle)")
          .font(.system(size: 14, weight: .heavy, design: .rounded))
          .foregroundStyle(p.textPrimary)
          .dotaroNumericTransition()
          .lineLimit(1)

        Text(String(format: "Spent %@%.0f / %@%.0f today", snap.safeCurrency, snap.safeTodaySpend, snap.safeCurrency, snap.safeDailyBudget))
          .font(.system(size: 11.5, weight: .semibold, design: .rounded))
          .foregroundStyle(p.textMuted)
          .dotaroNumericTransition()

        Spacer(minLength: 0)

        HStack(spacing: 5) {
          Image(systemName: "creditcard.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(snap.safeUnpaidBillsCount > 0 ? p.deadline : p.routine)
          Text(snap.safeNextBillSummary)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(p.textPrimary)
            .lineLimit(1)
        }

        HStack(spacing: 5) {
          Image(systemName: "gift.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(p.accent)
          Text(snap.safeNextBirthdaySummary)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(p.textMuted)
            .lineLimit(1)
        }
      }
      .padding(14)
      .dotaroWidgetBackground {
        LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
      }
      .widgetURL(URL(string: "dotaro://vault"))
    }
  }
}

@available(iOS 16.2, *)
struct DotaroVaultWidget: Widget {
  let kind = "DotaroVaultWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroVaultWidgetView(entry: entry)
    }
    .configurationDisplayName("Vault D-Day & Budget")
    .description("Pinned countdown, daily budget bar, upcoming bills & Circle birthdays on Home or Lock Screen.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
  }
}
