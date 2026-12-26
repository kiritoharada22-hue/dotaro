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
/// or AltStore match cleanly between Dotaro and its WidgetKit extension.
public enum DotaroSharedStore {
  private static let defaultGroup = "group.app.dotaro.dotaro"
  private static let snapshotKey = "dotaro_widget_snapshot_v1"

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
}
