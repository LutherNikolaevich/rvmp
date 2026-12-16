# Rvmp

A small native macOS menu bar app with modular habit timers:

- **Eye break** — the 20-20-20 rule. Every 20 minutes, look 20 feet away for 20 seconds.
- **Water** — a sip reminder every 45 minutes. Choose 30, 45, 60, or a custom interval.
- **Pomodoro** — 25 minute focus, 5 minute short break, and a 15 minute long break after every 4 completed focus sessions. Skip, pause, and optionally auto-start the next phase.

No accounts, no network, no telemetry. State and settings stay on the machine.

![menu bar app](https://img.shields.io/badge/platform-macOS%2014%2B-blue)

## Build and run

Requirements: macOS 14 or newer, Xcode command line tools with Swift 6.

```sh
make build    # release build of the package
make test     # run the test suite
make app      # build build/Rvmp.app (uses Rvmp Dev / Apple Development cert, else ad-hoc)
make run      # build and open the app
make install  # copy the app to /Applications
make clean    # remove build products
```

`make app` assembles a real application bundle, copies `Resources/Info.plist`, and signs the result using `SIGN_IDENTITY` (auto-detecting a `Rvmp Dev` or `Apple Development` certificate, falling back to ad-hoc `-`). There is no Xcode project; the package is built entirely with SwiftPM.

The app is an accessory (`LSUIElement`), so it has no Dock icon and no main window. Look for the timer count in the menu bar.

## First run and permissions

- **Setup Assistant** — on first launch a setup window lets you choose which modules to enable (`Eye break`, `Water`, `Pomodoro`). You can re-run it anytime from Settings → Modules → **Run Setup Assistant…**. Disabled modules are hidden from the menu bar popover.
- **Notifications** — requested once habit timers are enabled after onboarding. If permission is denied, reminders fall back to a small floating banner in the top-right corner of the screen, so the timers still work. Change permission later in System Settings → Notifications → Rvmp.
- **Launch at login** — enable it in Settings. Modern macOS registers the app with `SMAppService`; macOS may ask you to approve it in System Settings → General → Login Items. The toggle shows the real registration state and any error.
- **Screen lock and sleep** — habit timers pause automatically when the screen locks or the machine sleeps, and only the timers that were running resume afterwards.

## Using the app

The menu bar shows the icon of the next running timer to expire (or a pinned habit if chosen in Settings) and a countdown such as `07:12`. When every timer is paused it shows an hourglass instead of a frozen countdown. Disable the countdown in Settings if you prefer just the icon.

Click the menu bar item to open the popover:

- The app opens paused; nothing starts on launch or login.
- **Start all** starts every enabled timer from its configured interval. **Custom…** opens a small sheet with one-off minutes (1–600) for enabled timers for this run only; the sheet remembers your last custom values without changing your configured intervals.
- Each timer row has its own start/pause button and a skip button, so a timer can be started on its own.
- The eye row also has **Break now**, which triggers the eye break reminder immediately.
- **Pause all** stops every timer and freezes the menu bar countdown. While paused mid-session, the button becomes **Resume all** alongside a **Reset** icon button to return timers to their configured intervals.
- **Snooze 10m** pushes every enabled timer back by 10 minutes.
- While the popover is open, **Settings** opens with ⌘, and **Quit** with ⌘Q.

Once started, eye and water reminders keep repeating their interval automatically. Pomodoro moves to the next phase on its own only when **Auto-start next phase** is enabled; otherwise each next phase is loaded paused.

Skipping an eye or water timer restarts its interval. Skipping a pomodoro phase moves immediately to the next phase without counting the skipped focus session.

## Settings

Settings are stored in `UserDefaults` (bundle identifier `com.mcvoid.rvmp`).

| Setting | Default |
| --- | --- |
| Eye break enabled / interval | on / 20 min |
| Water enabled / interval | on / 45 min |
| Pomodoro enabled | on |
| Focus / short break / long break | 25 / 5 / 15 min |
| Long break after N focus sessions | 4 |
| Auto-start next pomodoro phase | off |
| Notification sound | on |
| Show countdown in menu bar | on |
| Menu bar timer | Next due |
| Launch at login | off |

## Architecture

- `Sources/RvmpCore/` — pure Foundation logic with no AppKit or SwiftUI. `Models.swift` holds the habits, `AppFeature`, pomodoro phases, events, timer state, configuration, and countdown formatting. `Engine.swift` is a value-type state machine: it receives absolute dates through `tick(now:)` and returns due events.
- `Sources/Rvmp/` — the app shell (`AppState`, `OnboardingView`, `MenuBarView`, `SettingsView`, `NotificationManager`, `LaunchAtLogin`, `Settings`).
- `Tests/RvmpCoreTests/`, `Tests/RvmpTests/` — XCTest coverage for timers, symbols, observation, and modular onboarding.

## Notes

- The app opens paused, and the menu bar only counts down running timers, so a paused app shows an hourglass.
- Timers use wall-clock dates, not a monotonic clock. A clock jump is clamped to a single tick of at most 5 seconds: timers never fire a burst, and a backward jump does not hand back time.
- The app intentionally has no custom menu bar chrome; it uses the standard `MenuBarExtra` window style and a native grouped settings form.
