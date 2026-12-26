# Tempo

One place for **Schedules**, **Deadlines**, and **Routines** — built in Flutter with a colorful, playful **3D Claymorphism** design system, offline-first **Drift (SQLite)** storage, escalating reminders, **3 native Android Home-Screen Widgets**, **Cloud Sync (Supabase)**, and **Google Calendar** integration.

## Included Features (MVP + v2 + v3)

- **Today Screen**: Natural-language Quick Add + Voice mic input, frosted-glass "Next Up" hero card, grouped Today Timeline (with clash warnings), Deadlines (live countdowns, priority, subtask progress, "start by" alerts), and Daily Routines (streaks with skip-day protection, step timers). Swipe right for Done, left for Snooze (with Undo).
- **Calendar**: Day / Week / Month views, time-clash detection, Holiday Mode (pauses repeating schedules & protects routine streaks), and one-tap **Copy Week**.
- **Focus & Routines**: Built-in **Pomodoro** ring timer linked to tasks, **12-Week Stats Heatmap**, interactive **Routine Step Timers**, Notes, Links, Attachments, and reusable **Templates**.
- **Notifications**: Escalating reminders (7d, 3d, 1d, 3h), Snooze/Done actions, Morning & Evening summaries, Quiet Hours, custom sound channels, Android reboot persistence, and iOS-ready 60-slot pending cap.
- **3 Native Android Home-Screen Widgets** (plus live in-app **Widget Studio**):
  1. `TempoTodayWidgetProvider` — Today Overview (4×2)
  2. `TempoCountdownWidgetProvider` — Deadline Countdown (2×2)
  3. `TempoChecklistWidgetProvider` — Routine Checklist (4×2)
- **Look & Themes**: Light / Dark / System mode + 5 playful 3D Claymorphism palettes (**Playful Toybox**, **Peach Sorbet**, **Matcha Cream**, **Lilac Marshmallow**, **Citrus Pop**).
- **Data & v3 Integrations**:
  - Versioned JSON Backup & Restore + Shareable Summary
  - **Supabase Cloud Sync & Cloud Share Codes** (`supabase/schema.sql`)
  - **Google Calendar v3** import & push sync
  - **Voice Quick-Add**, **Timetable Photo Scan & Batch Import**, and **GPS Location Reminders**

## Running Locally

### 1. Live Mobile Preview in Browser (Lightweight, No Emulator)
```bash
flutter run -d web-server --web-port 8080
```
Open `http://localhost:8080` in Chrome — on desktop screens Tempo wraps itself in an interactive `390×844` mobile preview frame with quick theme/dark-mode controls.

### 2. Run Automated Tests
```bash
flutter test
```

### 3. Build Android APK
```bash
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk` (ready to install on Android or upload to **Appetize.io** / **Firebase Test Lab**).

### 4. Cloud CI (GitHub Actions)
Push this repo to GitHub to run `.github/workflows/ci.yml` automatically:
- Analyzes and runs all tests
- Builds & uploads `tempo-android-apk` and `tempo-web-bundle` artifacts
- Optional manual trigger (`build_ios_ipa: true`) builds an unsigned `.ipa` on `macos-latest` for SideStore when you're ready for iOS!

## Connecting Supabase & Google Calendar
1. **Supabase**: Run `supabase/schema.sql` in your Supabase SQL Editor, then paste your **Project URL** and **Anon Key** in **Settings → Supabase Cloud Sync**.
2. **Google Calendar**: Paste an OAuth 2.0 Bearer Access Token (`calendar.events` scope) in **Settings → Google Calendar Sync** to pull upcoming events or push Tempo schedules.
