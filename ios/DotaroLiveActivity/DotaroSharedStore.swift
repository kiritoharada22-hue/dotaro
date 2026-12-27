import Foundation

public struct DotaroWidgetRow: Codable, Hashable, Identifiable {
  public var id: String
  public var type: String
  public var title: String
  public var subtitle: String
  public var done: Bool

  public init(id: String, type: String, title: String, subtitle: String, done: Bool) {
    self.id = id
    self.type = type
    self.title = title
    self.subtitle = subtitle
    self.done = done
  }
}

public struct DotaroWidgetSnapshot: Codable, Hashable {
  public var dateLabel: String
  public var summaryLine: String
  public var doneCount: Int
  public var totalCount: Int
  public var nextUpTitle: String
  public var nextUpSubtitle: String
  public var nextUpType: String
  public var topDeadlineTitle: String
  public var topDeadlineCountdown: String
  public var topDeadlinePriority: String
  public var topDeadlineProgress: Int
  public var topDeadlineDueEpochMs: Double
  public var todayRows: [DotaroWidgetRow]
  public var checklistRows: [DotaroWidgetRow]

  // Dotaro v3.0 Calm Life OS fields (optional for seamless backwards decoding)
  public var waterMl: Int?
  public var waterGoalMl: Int?
  public var proteinG: Int?
  public var proteinGoalG: Int?
  public var caffeineLabel: String?
  public var weeklyWorkouts: Int?
  public var weeklyRunKm: Double?
  public var nextSplitName: String?
  public var latestPrSummary: String?
  public var todayMood: String?
  public var todayMoodKey: String?
  public var moodWeek: [String]?
  public var clayDrops: Int?
  public var kilnCount: Int?
  public var pinnedCountdownTitle: String?
  public var pinnedCountdownDays: Int?
  public var todaySpend: Double?
  public var dailyBudget: Double?
  public var currency: String?
  public var nextBirthdaySummary: String?
  public var nextBillSummary: String?
  public var unpaidBillsCount: Int?
  public var lastSleepLabel: String?
  public var dynamicIslandForAllAlerts: Bool?

  public var safeWaterMl: Int { waterMl ?? 0 }
  public var safeWaterGoalMl: Int { max(500, waterGoalMl ?? 2200) }
  public var safeProteinG: Int { proteinG ?? 0 }
  public var safeProteinGoalG: Int { max(20, proteinGoalG ?? 130) }
  public var safeCaffeineLabel: String { caffeineLabel ?? "Clear now" }
  public var safeWeeklyWorkouts: Int { weeklyWorkouts ?? 0 }
  public var safeWeeklyRunKm: Double { weeklyRunKm ?? 0.0 }
  public var safeNextSplitName: String { nextSplitName ?? "Push Day" }
  public var safeLatestPrSummary: String { latestPrSummary ?? "Ready to train" }
  public var safeTodayMood: String { todayMood ?? "Tap to log" }
  public var safeTodayMoodKey: String { todayMoodKey ?? "none" }
  public var safeMoodWeek: [String] { moodWeek ?? ["none", "none", "none", "none", "none", "none", "none"] }
  public var safeClayDrops: Int { clayDrops ?? 0 }
  public var safeKilnCount: Int { kilnCount ?? 1 }
  public var safePinnedCountdownTitle: String { pinnedCountdownTitle ?? "No countdown" }
  public var safePinnedCountdownDays: Int { pinnedCountdownDays ?? 0 }
  public var safeTodaySpend: Double { todaySpend ?? 0.0 }
  public var safeDailyBudget: Double { max(1.0, dailyBudget ?? 45.0) }
  public var safeCurrency: String { currency ?? "$" }
  public var safeNextBirthdaySummary: String { nextBirthdaySummary ?? "Circle up to date" }
  public var safeNextBillSummary: String { nextBillSummary ?? "All bills clear" }
  public var safeUnpaidBillsCount: Int { unpaidBillsCount ?? 0 }
  public var safeLastSleepLabel: String { lastSleepLabel ?? "Auto-Sleep armed" }
  public var safeDynamicIslandAlerts: Bool { dynamicIslandForAllAlerts ?? true }

  public static let placeholder = DotaroWidgetSnapshot(
    dateLabel: "Today",
    summaryLine: "0 of 0 done",
    doneCount: 0,
    totalCount: 0,
    nextUpTitle: "Open Dotaro to sync",
    nextUpSubtitle: "Every dot in sight",
    nextUpType: "schedule",
    topDeadlineTitle: "No active deadlines",
    topDeadlineCountdown: "All clear",
    topDeadlinePriority: "Calm",
    topDeadlineProgress: 0,
    topDeadlineDueEpochMs: 0,
    todayRows: [],
    checklistRows: [],
    waterMl: 0,
    waterGoalMl: 2200,
    proteinG: 0,
    proteinGoalG: 130,
    caffeineLabel: "Clear now",
    weeklyWorkouts: 0,
    weeklyRunKm: 0.0,
    nextSplitName: "Push Day",
    latestPrSummary: "Ready to train",
    todayMood: "Tap to log",
    todayMoodKey: "none",
    moodWeek: ["none", "none", "none", "none", "none", "none", "none"],
    clayDrops: 0,
    kilnCount: 1,
    pinnedCountdownTitle: "No countdown",
    pinnedCountdownDays: 0,
    todaySpend: 0.0,
    dailyBudget: 45.0,
    currency: "$",
    nextBirthdaySummary: "Circle up to date",
    nextBillSummary: "All bills clear",
    unpaidBillsCount: 0,
    lastSleepLabel: "Auto-Sleep armed",
    dynamicIslandForAllAlerts: true
  )
}

/// SideStore-safe App Group resolver and shared UserDefaults bridge:
/// Dynamically reads the signed `com.apple.security.application-groups` entry
/// from `embedded.mobileprovision` so rewritten Team-ID App Groups on SideStore
/// or AltStore match cleanly between Dotaro, WidgetKit, and Siri App Intents.
public enum DotaroSharedStore {
  private static let defaultGroup = "group.app.dotaro.dotaro"
  private static let snapshotKey = "dotaro_widget_snapshot_v1"
  private static let pendingToggleKey = "dotaro_pending_routine_toggles_v2"
  private static let pendingSiriInboxKey = "dotaro_pending_siri_inbox_v2"
  private static let pendingStartFocusKey = "dotaro_pending_start_focus_v2"
  private static let pendingWaterTapsKey = "dotaro_pending_water_taps_v3"
  private static let pendingProteinTapsKey = "dotaro_pending_protein_taps_v3"
  private static let pendingMoodKey = "dotaro_pending_mood_v3"
  private static let pendingStartRunKey = "dotaro_pending_start_run_v3"
  private static let pendingSleepCheckActionKey = "dotaro_pending_sleep_check_action_v3"
  private static let pendingSleepCheckActionEpochMsKey = "dotaro_pending_sleep_check_action_epoch_ms_v3"
  private static let pendingDeepLinkKey = "dotaro_pending_deep_link_v3"

  public static func resolveAppGroupId() -> String {
    if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
       let data = try? Data(contentsOf: url),
       let text = String(data: data, encoding: .isoLatin1),
       let startRange = text.range(of: "<?xml"),
       let endRange = text.range(of: "</plist>") {
      let plistString = String(text[startRange.lowerBound..<endRange.upperBound])
      if let plistData = plistString.data(using: .utf8),
         let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
         let entitlements = plist["Entitlements"] as? [String: Any],
         let groups = entitlements["com.apple.security.application-groups"] as? [String],
         let first = groups.first, !first.isEmpty {
        return first
      }
    }
    return defaultGroup
  }

  private static func sharedDefaults() -> UserDefaults? {
    let groupId = resolveAppGroupId()
    return UserDefaults(suiteName: groupId) ?? UserDefaults(suiteName: defaultGroup)
  }

  public static func saveSnapshotJson(_ json: String) -> Bool {
    guard let defaults = sharedDefaults() else { return false }
    defaults.set(json, forKey: snapshotKey)
    defaults.synchronize()
    return true
  }

  public static func loadSnapshot() -> DotaroWidgetSnapshot {
    guard let defaults = sharedDefaults(),
          let raw = defaults.string(forKey: snapshotKey),
          let data = raw.data(using: .utf8),
          let decoded = try? JSONDecoder().decode(DotaroWidgetSnapshot.self, from: data) else {
      return .placeholder
    }
    return decoded
  }

  private static func saveSnapshotStruct(_ snap: DotaroWidgetSnapshot, defaults: UserDefaults) {
    if let encoded = try? JSONEncoder().encode(snap),
       let jsonStr = String(data: encoded, encoding: .utf8) {
      defaults.set(jsonStr, forKey: snapshotKey)
    }
  }

  /// Called by iOS 17+ Interactive Home Screen Widget (`ToggleRoutineIntent`):
  public static func enqueueToggledRoutine(id: String) {
    guard let defaults = sharedDefaults(), !id.isEmpty else { return }
    var queue = defaults.stringArray(forKey: pendingToggleKey) ?? []
    queue.append(id)
    defaults.set(queue, forKey: pendingToggleKey)

    var snap = loadSnapshot()
    var flippedToDone: Bool? = nil
    for idx in snap.checklistRows.indices {
      if snap.checklistRows[idx].id == id {
        snap.checklistRows[idx].done.toggle()
        flippedToDone = snap.checklistRows[idx].done
      }
    }
    for idx in snap.todayRows.indices {
      if snap.todayRows[idx].id == id, let val = flippedToDone {
        snap.todayRows[idx].done = val
      }
    }
    if let val = flippedToDone {
      snap.doneCount = max(0, min(snap.totalCount, snap.doneCount + (val ? 1 : -1)))
      snap.summaryLine = "\(snap.doneCount) of \(snap.totalCount) done"
    }
    saveSnapshotStruct(snap, defaults: defaults)
    defaults.synchronize()
  }

  public static func drainPendingToggledRoutines() -> [String] {
    guard let defaults = sharedDefaults() else { return [] }
    let list = defaults.stringArray(forKey: pendingToggleKey) ?? []
    if !list.isEmpty {
      defaults.removeObject(forKey: pendingToggleKey)
      defaults.synchronize()
    }
    return list
  }

  public static func enqueueSiriInbox(title: String) {
    guard let defaults = sharedDefaults() else { return }
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    var queue = defaults.stringArray(forKey: pendingSiriInboxKey) ?? []
    queue.append(trimmed)
    defaults.set(queue, forKey: pendingSiriInboxKey)
    defaults.synchronize()
  }

  public static func drainPendingSiriInbox() -> [String] {
    guard let defaults = sharedDefaults() else { return [] }
    let list = defaults.stringArray(forKey: pendingSiriInboxKey) ?? []
    if !list.isEmpty {
      defaults.removeObject(forKey: pendingSiriInboxKey)
      defaults.synchronize()
    }
    return list
  }

  public static func setPendingStartFocus(minutes: Int) {
    guard let defaults = sharedDefaults() else { return }
    defaults.set(max(5, min(90, minutes)), forKey: pendingStartFocusKey)
    defaults.synchronize()
  }

  public static func consumePendingStartFocus() -> Int? {
    guard let defaults = sharedDefaults() else { return nil }
    let mins = defaults.integer(forKey: pendingStartFocusKey)
    if mins > 0 {
      defaults.removeObject(forKey: pendingStartFocusKey)
      defaults.synchronize()
      return mins
    }
    return nil
  }

  // MARK: - v3.0 Interactive Widget & Siri Queues (Water, Protein, Mood, Run)

  public static func enqueueWaterTap() {
    guard let defaults = sharedDefaults() else { return }
    let next = defaults.integer(forKey: pendingWaterTapsKey) + 1
    defaults.set(next, forKey: pendingWaterTapsKey)

    var snap = loadSnapshot()
    snap.waterMl = snap.safeWaterMl + 250
    snap.clayDrops = snap.safeClayDrops + 4
    saveSnapshotStruct(snap, defaults: defaults)
    defaults.synchronize()
  }

  public static func drainPendingWaterTaps() -> Int {
    guard let defaults = sharedDefaults() else { return 0 }
    let count = defaults.integer(forKey: pendingWaterTapsKey)
    if count > 0 {
      defaults.removeObject(forKey: pendingWaterTapsKey)
      defaults.synchronize()
    }
    return count
  }

  public static func enqueueProteinTap() {
    guard let defaults = sharedDefaults() else { return }
    let next = defaults.integer(forKey: pendingProteinTapsKey) + 1
    defaults.set(next, forKey: pendingProteinTapsKey)

    var snap = loadSnapshot()
    snap.proteinG = snap.safeProteinG + 25
    snap.clayDrops = snap.safeClayDrops + 4
    saveSnapshotStruct(snap, defaults: defaults)
    defaults.synchronize()
  }

  public static func drainPendingProteinTaps() -> Int {
    guard let defaults = sharedDefaults() else { return 0 }
    let count = defaults.integer(forKey: pendingProteinTapsKey)
    if count > 0 {
      defaults.removeObject(forKey: pendingProteinTapsKey)
      defaults.synchronize()
    }
    return count
  }

  public static func enqueueMoodLog(moodKey: String, moodLabel: String) {
    guard let defaults = sharedDefaults(), !moodKey.isEmpty else { return }
    defaults.set(moodKey, forKey: pendingMoodKey)

    var snap = loadSnapshot()
    snap.todayMoodKey = moodKey
    snap.todayMood = moodLabel
    var week = snap.safeMoodWeek
    if !week.isEmpty {
      week[week.count - 1] = moodKey
      snap.moodWeek = week
    }
    saveSnapshotStruct(snap, defaults: defaults)
    defaults.synchronize()
  }

  public static func drainPendingMoodKey() -> String? {
    guard let defaults = sharedDefaults() else { return nil }
    let key = defaults.string(forKey: pendingMoodKey)
    if key != nil {
      defaults.removeObject(forKey: pendingMoodKey)
      defaults.synchronize()
    }
    return key
  }

  public static func setPendingStartMorningRun() {
    guard let defaults = sharedDefaults() else { return }
    defaults.set(true, forKey: pendingStartRunKey)
    defaults.synchronize()
  }

  public static func consumePendingStartMorningRun() -> Bool {
    guard let defaults = sharedDefaults() else { return false }
    let flag = defaults.bool(forKey: pendingStartRunKey)
    if flag {
      defaults.removeObject(forKey: pendingStartRunKey)
      defaults.synchronize()
    }
    return flag
  }

  public static func setSleepCheckAction(_ action: String) {
    guard let defaults = sharedDefaults(), !action.isEmpty else { return }
    defaults.set(action, forKey: pendingSleepCheckActionKey)
    defaults.set(Date().timeIntervalSince1970 * 1000.0, forKey: pendingSleepCheckActionEpochMsKey)
    defaults.synchronize()
  }

  public static func drainSleepCheckAction() -> String? {
    guard let defaults = sharedDefaults() else { return nil }
    let val = defaults.string(forKey: pendingSleepCheckActionKey)
    if val != nil {
      defaults.removeObject(forKey: pendingSleepCheckActionKey)
      defaults.synchronize()
    }
    return val
  }

  public static func drainSleepCheckActionTimestampMs() -> Double? {
    guard let defaults = sharedDefaults() else { return nil }
    let ts = defaults.double(forKey: pendingSleepCheckActionEpochMsKey)
    if ts > 0 {
      defaults.removeObject(forKey: pendingSleepCheckActionEpochMsKey)
      defaults.synchronize()
      return ts
    }
    return nil
  }

  public static func setPendingDeepLink(_ route: String) {
    guard let defaults = sharedDefaults(), !route.isEmpty else { return }
    defaults.set(route, forKey: pendingDeepLinkKey)
    defaults.synchronize()
  }

  public static func drainPendingDeepLink() -> String? {
    guard let defaults = sharedDefaults() else { return nil }
    let val = defaults.string(forKey: pendingDeepLinkKey)
    if val != nil {
      defaults.removeObject(forKey: pendingDeepLinkKey)
      defaults.synchronize()
    }
    return val
  }
}
