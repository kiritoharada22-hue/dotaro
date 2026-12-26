# PRD: Tempo (working name)
## Goal
One place for schedules, deadlines and routines, visible without opening the app. Flutter, iPhone first, Android too. One user for now; possible release later.
## Success
- Add an item in under 10 seconds.
- No missed deadline during 2 weeks of daily use.
- Widget matches the app after every change.
## Requirements
| Area | Features | Release |
|---|---|---|
| Schedule | repeating and alternating-week events | MVP |
| Deadlines | countdown, priority | MVP |
| Deadlines | subtasks, progress, "start by" alerts | v2 |
| Routines | daily checklist, streaks with skip days | MVP |
| Routines | step timers, stats heatmap | v2 |
| Notifications | escalating reminders, snooze/done actions | MVP |
| Notifications | morning/evening summary, quiet hours, custom sounds | v2 |
| Notifications | location reminders | v3 |
| Widgets | Today overview | MVP |
| Widgets | countdown, checklist, lock screen, Live Activity | v2 |
| Calendar | day/week/month, clash warnings, holiday mode | v2 |
| Speed | quick add, templates, copy week | v2 |
| Focus | Pomodoro, notes, links, attachments | v2 |
| Look | light and dark | MVP |
| Look | themes | v2 |
| Data | backup and restore file | MVP |
| Later | voice, timetable photo, Google Calendar, sync, sharing | v3 |

## Technical notes
- Local database: Drift (SQLite). Notifications: flutter_local_notifications. Widgets: home_widget, with SwiftUI (iOS) and Kotlin (Android).
- Check each package's current version and setup before use.
- iOS keeps 64 pending local notifications: schedule the nearest first and refill when the app opens (reminders can run out if it stays closed).
- iOS has no custom pop-ups over other apps.
- Widgets refresh when iOS allows; use system countdown text.
- .ipa built on a Mac CI runner (GitHub Actions or Codemagic), installed with SideStore via iloader. Free Apple ID: refresh every 7 days. Widgets need the extension kept and an App Group.
## Data
Item(id, type, title, notes, start, due, repeatRule, priority, status)
Completion(itemId, date, state: done/skipped)
Reminder(itemId, fireAt, notificationId)
