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
    checklistRows: []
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

  /// Called by iOS 17+ Interactive Home Screen Widget (`ToggleRoutineIntent`):
  /// queues the routine ID for Flutter reconciliation AND immediately flips the
  /// cached snapshot so the Home Screen widget updates instantaneously!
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
    if let encoded = try? JSONEncoder().encode(snap),
       let jsonStr = String(data: encoded, encoding: .utf8) {
      defaults.set(jsonStr, forKey: snapshotKey)
    }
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
}
