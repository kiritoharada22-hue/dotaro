import Foundation

#if canImport(AppIntents)
import AppIntents
#if canImport(WidgetKit)
import WidgetKit
#endif

@available(iOS 16.0, *)
struct AddDotToInboxIntent: AppIntent {
  static var title: LocalizedStringResource = "Add a Dot to Dotaro"
  static var description = IntentDescription("Captures a quick thought straight into your Dotaro Brain Dump Inbox.")
  static var openAppWhenRun: Bool = false

  @Parameter(title: "Thought")
  var thought: String

  func perform() async throws -> some IntentResult & ProvidesDialog {
    DotaroSharedStore.enqueueSiriInbox(title: thought)
    return .result(dialog: "Added \"\(thought)\" to your Dotaro Inbox.")
  }
}

@available(iOS 16.0, *)
struct StartDotaroFocusIntent: AppIntent {
  static var title: LocalizedStringResource = "Start Dotaro Focus"
  static var description = IntentDescription("Opens Dotaro and starts a calm Focus sprint — ideal for the iPhone Action Button.")
  static var openAppWhenRun: Bool = true

  @Parameter(title: "Minutes", default: 25)
  var minutes: Int

  func perform() async throws -> some IntentResult & ProvidesDialog {
    DotaroSharedStore.setPendingStartFocus(minutes: minutes)
    return .result(dialog: "Starting a \(minutes)-minute Dotaro focus sprint.")
  }
}

@available(iOS 16.0, *)
struct ShowNextDotIntent: AppIntent {
  static var title: LocalizedStringResource = "What's Next in Dotaro"
  static var description = IntentDescription("Reads your next scheduled item and today's progress from Dotaro.")
  static var openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let snap = DotaroSharedStore.loadSnapshot()
    let message = "Next up in Dotaro: \(snap.nextUpTitle). \(snap.doneCount) of \(snap.totalCount) dots complete today."
    return .result(dialog: IntentDialog(stringLiteral: message))
  }
}

@available(iOS 16.0, *)
struct LogWaterSiriIntent: AppIntent {
  static var title: LocalizedStringResource = "Log Water in Dotaro"
  static var description = IntentDescription("Adds 250ml of water to your Dotaro hydration carafe.")
  static var openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    DotaroSharedStore.enqueueWaterTap()
    #if canImport(WidgetKit)
    WidgetCenter.shared.reloadAllTimelines()
    #endif
    let snap = DotaroSharedStore.loadSnapshot()
    return .result(dialog: "Logged 250ml water in Dotaro. Today: \(snap.safeWaterMl) of \(snap.safeWaterGoalMl) ml.")
  }
}

@available(iOS 16.0, *)
struct StartMorningRunSiriIntent: AppIntent {
  static var title: LocalizedStringResource = "Start Morning Run in Dotaro"
  static var description = IntentDescription("Opens Dotaro Fitness Studio and starts GPS Morning Run tracking.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    DotaroSharedStore.setPendingStartMorningRun()
    return .result(dialog: "Opening Dotaro to start your GPS Morning Run.")
  }
}

@available(iOS 17.0, *)
struct DotaroAppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: AddDotToInboxIntent(),
      phrases: [
        "Add a dot in \(.applicationName)",
        "Capture thought in \(.applicationName)"
      ],
      shortTitle: "Add Dot",
      systemImageName: "plus.circle.fill"
    )
    AppShortcut(
      intent: StartDotaroFocusIntent(),
      phrases: [
        "Start focus in \(.applicationName)",
        "Begin deep focus with \(.applicationName)"
      ],
      shortTitle: "Start Focus",
      systemImageName: "timer"
    )
    AppShortcut(
      intent: ShowNextDotIntent(),
      phrases: [
        "What's next in \(.applicationName)",
        "Check today in \(.applicationName)"
      ],
      shortTitle: "What's Next",
      systemImageName: "sun.max.fill"
    )
    AppShortcut(
      intent: LogWaterSiriIntent(),
      phrases: [
        "Log water in \(.applicationName)",
        "Add water to \(.applicationName)"
      ],
      shortTitle: "Log Water",
      systemImageName: "drop.fill"
    )
    AppShortcut(
      intent: StartMorningRunSiriIntent(),
      phrases: [
        "Start morning run in \(.applicationName)",
        "Start run with \(.applicationName)"
      ],
      shortTitle: "Morning Run",
      systemImageName: "figure.run"
    )
  }
}
#endif
