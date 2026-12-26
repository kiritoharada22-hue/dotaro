import Foundation

#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.2, *)
public struct DotaroActivityAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    public var title: String
    public var badge: String
    public var accent: String
    public var kind: String
    public var startEpochMs: Double
    public var endEpochMs: Double
    public var isPaused: Bool
    public var pausedRemainingSeconds: Int

    public init(
      title: String,
      badge: String,
      accent: String,
      kind: String,
      startEpochMs: Double,
      endEpochMs: Double,
      isPaused: Bool,
      pausedRemainingSeconds: Int
    ) {
      self.title = title
      self.badge = badge
      self.accent = accent
      self.kind = kind
      self.startEpochMs = startEpochMs
      self.endEpochMs = endEpochMs
      self.isPaused = isPaused
      self.pausedRemainingSeconds = pausedRemainingSeconds
    }
  }

  public var activityId: String

  public init(activityId: String) {
    self.activityId = activityId
  }
}
#endif
