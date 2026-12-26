import SwiftUI
import WidgetKit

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

  func color(forType type: String) -> Color {
    switch type {
    case "deadline": return deadline
    case "routine": return routine
    default: return schedule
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
}

@available(iOS 16.2, *)
private func liveCountdownRange(dueEpochMs: Double, now: Date) -> ClosedRange<Date>? {
  guard dueEpochMs > 0 else { return nil }
  let due = Date(timeIntervalSince1970: dueEpochMs / 1000.0)
  let remaining = due.timeIntervalSince(now)
  guard remaining > 60 && remaining <= 86400 else { return nil }
  return now...due
}

// MARK: - 1. Today Overview (Home Medium + Lock Screen Rectangular)

@available(iOS 16.2, *)
struct DotaroTodayWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: DotaroWidgetEntry

  var body: some View {
    switch family {
    case .accessoryRectangular:
      lockRectangularView
    default:
      homeMediumView
    }
  }

  private var lockRectangularView: some View {
    let snap = entry.snapshot
    return VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 4) {
        Image(systemName: snap.nextUpType == "deadline" ? "hourglass" : "sun.max.fill")
          .font(.system(size: 10, weight: .bold))
        Text("DOTARO · \(snap.doneCount)/\(snap.totalCount)")
          .font(.system(size: 10, weight: .heavy, design: .rounded))
          .lineLimit(1)
      }
      .widgetAccentable()

      Text(snap.nextUpTitle)
        .font(.system(size: 13, weight: .bold, design: .rounded))
        .lineLimit(1)

      Text(snap.nextUpSubtitle)
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .dotaroWidgetBackground { Color.clear }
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
}

@available(iOS 16.2, *)
struct DotaroTodayWidget: Widget {
  let kind = "DotaroTodayWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DotaroTimelineProvider()) { entry in
      DotaroTodayWidgetView(entry: entry)
    }
    .configurationDisplayName("Dotaro Today")
    .description("Today's schedule, deadlines, and progress on your Home or Lock Screen.")
    .supportedFamilies([.systemMedium, .accessoryRectangular])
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

  private var lockRectangularView: some View {
    let snap = entry.snapshot
    let liveRange = liveCountdownRange(dueEpochMs: snap.topDeadlineDueEpochMs, now: entry.date)
    return VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 4) {
        Image(systemName: "hourglass")
          .font(.system(size: 10, weight: .bold))
        Text("DEADLINE · \(snap.topDeadlinePriority.uppercased())")
          .font(.system(size: 10, weight: .heavy, design: .rounded))
          .lineLimit(1)
      }
      .widgetAccentable()

      Text(snap.topDeadlineTitle)
        .font(.system(size: 13, weight: .bold, design: .rounded))
        .lineLimit(1)

      if let range = liveRange {
        Text(timerInterval: range, countsDown: true)
          .font(.system(size: 12, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(.secondary)
      } else {
        Text(snap.topDeadlineCountdown)
          .font(.system(size: 11.5, weight: .medium, design: .rounded))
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
    .description("Live countdown to your nearest deadline on Home or Lock Screen.")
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
    .description("Track your daily routine check-ins and streaks on your Home Screen.")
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
    .description("A calm progress ring showing today's completed dots right on your Lock Screen.")
    .supportedFamilies([.accessoryCircular, .accessoryInline])
  }
}
